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
