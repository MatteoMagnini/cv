# cv
Curriculum vitae

Run the generators from the repository root with Ruby and the `bibtex-ruby` and `nokogiri` gems.

```sh
ruby publications_scraper.rb
ruby scholar_scraper.rb
latexmk -pdf -shell-escape cv.tex publications_list.tex
```

The bibliography combines DBLP with the entries in `bibtex/`. If the BibTeX
export is unavailable, the generator queries DBLP's SPARQL endpoint. The
checked-in entries also support builds without a DBLP connection.

The workflow uses `scholar_fallback.tex` when Google Scholar cannot serve its
citation table. Set the optional `SERPAPI_KEY` Actions secret to fetch the
table via SerpApi first. With `--update-fallback`, a complete citation table
replaces the fallback when a comparable value increases and none decreases.
The lifetime values are compared across different rolling windows. The
workflow pushes a changed fallback from the default branch after publishing
both PDFs.

## Website data

The website reads the bibliography, talks, teaching, projects, visits and thesis
supervision from this repository. Add or edit talks in `talks.tex`. Each
`\cvtalk` row has a stable ID, an ISO date, a type, a venue, a city, a country,
a format, a title and optional LaTeX links. Use `In person`, `Online` or
`Materials only` for the format. Keep published IDs when editing records. To put an in-person talk in a new city
on the map, add its `City, Country` key to `talk_locations.json` with
`[latitude, longitude]` coordinates.

Teaching is maintained in the existing sections in `cv.tex`. Give each new
appointment a unique `% site-id: ...` comment immediately before its
`\item`. The ID is used for its public URL.

The same bibliography generator can emit a website export with
`ruby publications_scraper.rb --website-json publications.json`. This export
requires a working DBLP source so a failed refresh cannot replace a complete
website bibliography with the local fallback.

Use `online_date` (YYYY-MM-DD) in a local BibTeX entry when the first online
publication date is known. The website uses it for the timeline and the CV
keeps the publisher's citation year in `year`.
