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
