#!/usr/bin/env ruby
# frozen_string_literal: true

require 'json'
require 'open-uri'
require 'optparse'
require 'openssl'
require 'socket'
require 'tempfile'
require 'timeout'
require_relative 'include_missing_papers'
require_relative 'bibtex_prettifier'

AUTHOR_PID = '329/5724'
DBLP_BIBTEX = "https://dblp.org/pid/#{AUTHOR_PID}.bib"
DBLP_SPARQL = 'https://sparql.dblp.org/sparql'
ONLINE_TYPES = %i[article inproceedings].freeze

def fetch(url, accept)
  URI.open(url, 'Accept' => accept, open_timeout: 10, read_timeout: 20, &:read)
end

def dblp_export
  source = fetch(DBLP_BIBTEX, 'application/x-bibtex, text/plain').force_encoding('UTF-8')
  raise IOError, 'expected a BibTeX export' unless source.lstrip.start_with?('@')

  bibliography = BibTeX.parse(source)
  raise IOError, 'invalid BibTeX export' unless bibliography.errors.empty?

  entries = bibliography.entries.values.select { |entry| ONLINE_TYPES.include?(entry.type) }
  raise IOError, 'export has no journal or conference entries' if entries.empty?

  entries
end

def dblp_rdf_rows
  query = <<~SPARQL
    PREFIX dblp: <https://dblp.org/rdf/schema#>
    SELECT DISTINCT ?work ?kind ?title ?year ?venue ?pages ?doi ?ordinal ?author WHERE {
      VALUES ?kind { dblp:Article dblp:Inproceedings }
      ?work a ?kind ;
        dblp:authoredBy <https://dblp.org/pid/#{AUTHOR_PID}> ;
        dblp:title ?title ;
        dblp:yearOfPublication ?year ;
        dblp:hasSignature ?signature .
      ?signature a dblp:AuthorSignature ;
        dblp:signatureOrdinal ?ordinal ;
        dblp:signatureDblpName ?author .
      OPTIONAL { ?work dblp:publishedIn ?venue }
      OPTIONAL { ?work dblp:pagination ?pages }
      OPTIONAL { ?work dblp:doi ?doi }
    }
    ORDER BY ?work ?ordinal ?doi
  SPARQL
  query_string = URI.encode_www_form(query: query, format: 'json')
  response = JSON.parse(fetch("#{DBLP_SPARQL}?#{query_string}", 'application/sparql-results+json'))
  rows = response.dig('results', 'bindings')
  raise IOError, 'SPARQL returned no journal or conference entries' unless rows.is_a?(Array) && !rows.empty?

  rows.map { |row| row.transform_values { |binding| binding.fetch('value') } }
end

LATEX_CHARACTERS = {
  '\\' => '\textbackslash{}', '{' => '\{', '}' => '\}', '&' => '\&',
  '%' => '\%', '#' => '\#', '_' => '\_', '$' => '\$',
  '~' => '\textasciitilde{}', '^' => '\textasciicircum{}'
}.freeze

def escape_latex(value)
  value&.gsub(/[\\{}&%#_$~^]/, LATEX_CHARACTERS)
end

def dblp_rdf
  dblp_rdf_rows.group_by { |row| row.fetch('work') }.map do |work, rows|
    record = rows.first
    type = record.fetch('kind').split('#').last.downcase.to_sym
    author_names = rows.map { |row| [Integer(row.fetch('ordinal')), row.fetch('author')] }
    authors = author_names.uniq.sort_by(&:first).map { |_, name| escape_latex(name) }
    fields = {
      author: authors.join(' and '),
      title: "{#{escape_latex(record.fetch('title'))}}",
      year: record.fetch('year'),
      pages: record['pages']&.sub(/(?<=\d)-(?=\d)/, '--'),
      doi: record['doi']&.sub(%r{\Ahttps?://(?:dx\.)?doi\.org/}i, ''),
      url: work
    }
    fields[type == :article ? :journal : :booktitle] = escape_latex(record['venue'])
    key = "DBLP:#{work.split('/rec/', 2).fetch(1)}"
    BibTeX::Entry.new(bibtex_type: type, bibtex_key: key, **fields.compact)
  end
end

def live_publications
  [[:dblp_export, 'DBLP BibTeX export'], [:dblp_rdf, 'DBLP SPARQL']].each do |method, source|
    entries = send(method)
    puts "Loaded #{entries.size} publications from #{source}."
    return entries
  rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError,
         JSON::ParserError, KeyError, ArgumentError => error
    warn "#{source} unavailable (#{error.message.lines.first.strip})."
  end
  warn 'Using the checked-in bibliography.'
  []
end

def write_publication_export(bibliography, path)
  local_entries = Dir.glob('bibtex/*.bib').flat_map do |file|
    BibTeX.open(file).entries.values.map { |entry| [file, entry] }
  end

  rows = bibliography.entries.values.map do |entry|
    local = local_entries.find { |_, candidate| same_publication?(entry, candidate) }
    fields = %i[title year online_date journal booktitle note doi url].to_h do |field|
      [field, entry[field]&.to_s]
    end
    fields.merge(
      id: entry.key, type: entry.type, authors: entry.author&.map(&:display_order),
      bibtex_file: local&.first
    ).compact
  end
  File.write(path, JSON.pretty_generate(rows) + "\n")
end

if $PROGRAM_NAME == __FILE__
  export_path = nil
  OptionParser.new do |options|
    options.on('--website-json PATH', 'Export the bibliography as JSON for the website') { |path| export_path = path }
  end.parse!

  online = live_publications
  abort 'DBLP unavailable. Keep the last complete website snapshot and retry later.' if export_path && online.empty?

  bibliography = BibTeX::Bibliography.new
  bibliography.add(*online)
  include_missing_papers(bibliography)
  clean_bibliography(bibliography)
  abort 'No publications available for the CV.' if bibliography.entries.empty?

  Tempfile.create(['bibliography', '.bib'], '.', encoding: 'UTF-8') do |output|
    output.write(bibliography.to_s)
    output.close
    File.rename(output.path, 'bibliography.bib')
  end
  write_publication_export(bibliography, export_path) if export_path
  puts "Generated bibliography.bib with #{bibliography.entries.size} publications."
end
