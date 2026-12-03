#!/usr/bin/env ruby
# frozen_string_literal: true

require 'date'
require 'json'
require 'nokogiri'
require 'open-uri'
require 'openssl'
require 'socket'
require 'timeout'

SCHOLAR_ID = 'iJDPEaUAAAAJ'
SCHOLAR_URL = "https://scholar.google.com/citations?user=#{SCHOLAR_ID}&hl=en"
FALLBACK_FILE = 'scholar_fallback.tex'
METRICS = [['citations', 'Citations'], ['h_index', 'h-Index'], ['i10_index', 'i10-Index']].freeze

def metric_number(value)
  number = value.to_s.strip
  raise ArgumentError, 'invalid citation count' unless number.match?(/\A(?:\d+|\d{1,3}(?:,\d{3})+)\z/)

  Integer(number.delete(','), 10)
end

def scholar_metrics(year, overall, recent)
  overall = overall.map { |value| metric_number(value) }
  recent = recent.map { |value| metric_number(value) }
  unless overall.size == METRICS.size && recent.size == METRICS.size &&
         recent.zip(overall).all? { |period, total| period <= total }
    raise ArgumentError, 'invalid citation statistics'
  end

  { year: year, overall: overall, recent: recent }
end

def parse_scholar_profile(html)
  table = Nokogiri::HTML(html).at_css('#gsc_rsb_st')
  raise ArgumentError, 'citation table missing from the profile' unless table

  year = table.css('th').filter_map { |cell| cell.text.strip[/\ASince[[:space:]]+(\d{4})\z/i, 1] }.first
  raise ArgumentError, 'citation window missing from the profile' unless year

  rows = table.css('tr').to_h do |row|
    label, overall, recent = row.css('td').map { |cell| cell.text.strip }
    [label&.downcase, [overall, recent]]
  end
  overall, recent = METRICS.map { |_, label| rows.fetch(label.downcase) }.transpose
  scholar_metrics(year, overall, recent)
end

def parse_scholar_api(body)
  response = JSON.parse(body)
  rows = response.dig('cited_by', 'table') if response.is_a?(Hash)
  raise ArgumentError, 'citation table missing from the API response' unless rows.is_a?(Array) && !rows.empty?

  rows = rows.reduce({}, :merge)
  window = rows.fetch('citations').keys.find { |key| key.match?(/\Asince_\d{4}\z/) }
  raise ArgumentError, 'citation window missing from the API response' unless window

  overall, recent = METRICS.map do |key, _|
    row = rows.fetch(key)
    [row.fetch('all'), row.fetch(window)]
  end.transpose
  scholar_metrics(window.delete_prefix('since_'), overall, recent)
end

def fetch_scholar_metrics
  sources = []
  key = ENV['SERPAPI_KEY'].to_s
  unless key.empty?
    query = URI.encode_www_form(engine: 'google_scholar_author', author_id: SCHOLAR_ID, hl: 'en', api_key: key)
    sources << ['SerpApi', "https://serpapi.com/search.json?#{query}", method(:parse_scholar_api)]
  end
  sources << ['Google Scholar', SCHOLAR_URL, method(:parse_scholar_profile)]

  sources.each do |name, url, parser|
    body = URI.open(url, open_timeout: 10, read_timeout: 15, &:read)
    metrics = parser.call(body)
    puts "Loaded the complete citation table from #{name}."
    return metrics
  rescue OpenURI::HTTPError => error
    warn "#{name} unavailable (HTTP #{error.io.status.first})."
  rescue ArgumentError => error
    detail = name == 'Google Scholar' ? error.message : error.class
    warn "#{name} unavailable (#{detail})."
  rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError,
         JSON::ParserError, KeyError, TypeError => error
    # Request errors can include the full API URL.
    warn "#{name} unavailable (#{error.class})."
  end
  nil
end

def read_fallback_metrics(tex)
  values = METRICS.map do |_, label|
    tex.scan(/\\item #{Regexp.escape(label)}:\s*([\d,]+)[ \t]*$/)
       .flatten
  end
  raise ArgumentError, 'expected six values in the Scholar fallback' unless values.all? { |pair| pair.size == 2 }

  year = tex[/\\item\[\]\s*Since (\d{4})/, 1]
  overall, recent = values.transpose
  scholar_metrics(year, overall, recent)
end

def metrics_grew?(live, fallback)
  previous = fallback.fetch(:overall)
  current = live.fetch(:overall)
  if live[:year] == fallback[:year]
    previous += fallback.fetch(:recent)
    current += live.fetch(:recent)
  end

  comparisons = current.zip(previous).map { |new_value, old_value| new_value <=> old_value }
  !comparisons.include?(-1) && comparisons.include?(1)
end

def render_metrics(metrics, date: Date.today)
  overall = metrics.fetch(:overall)
  recent = metrics.fetch(:recent)
  <<~TeX
    % !TeX root = cv.tex
    \\textbf{\\href{#{SCHOLAR_URL.gsub('&') { '\\&' }}}{Google Scholar metrics as of #{date}}}
    \\medskip
    \\centering
    \\begin{minipage}{.4\\textwidth}
        \\begin{outerlist}
            \\item[] Overall
            \\begin{innerlist}
                \\item Citations: #{overall[0]}
                \\item h-Index: #{overall[1]}
                \\item i10-Index: #{overall[2]}
            \\end{innerlist}
        \\end{outerlist}
    \\end{minipage}
    \\hfill
    \\begin{minipage}{.4\\textwidth}
        \\begin{outerlist}
            \\item[] Since #{metrics.fetch(:year)}
            \\begin{innerlist}
                \\item Citations: #{recent[0]}
                \\item h-Index: #{recent[1]}
                \\item i10-Index: #{recent[2]}
            \\end{innerlist}
        \\end{outerlist}
    \\end{minipage}
    \\vspace{1em}
  TeX
end

if $PROGRAM_NAME == __FILE__
  fallback = File.read(FALLBACK_FILE)
  fallback_metrics = read_fallback_metrics(fallback)
  live_metrics = fetch_scholar_metrics

  if live_metrics
    tex = render_metrics(live_metrics)
    if ARGV.include?('--update-fallback') && metrics_grew?(live_metrics, fallback_metrics)
      File.write(FALLBACK_FILE, tex)
      puts 'Updated the bibliometrics fallback.'
    end
  else
    tex = fallback
    warn 'Using the checked-in Google Scholar metrics.'
  end

  File.write('scholar.tex', tex)
end
