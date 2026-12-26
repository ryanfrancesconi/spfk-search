# SPFKSearch

[![Version](https://img.shields.io/github/v/tag/ryanfrancesconi/spfk-search)](https://github.com/ryanfrancesconi/spfk-search/tags)
[![Swift](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fryanfrancesconi%2Fspfk-search%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/ryanfrancesconi/spfk-search)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fryanfrancesconi%2Fspfk-search%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/ryanfrancesconi/spfk-search)

Text search for media libraries: literal matching of typed text ranked by where it matches,
structured search criteria, find and replace, related-word expansion and near-spelling correction,
and similarity: ranking files by vectors of their content against a reference file, a place or typed
words. It parses, matches and ranks; it does not store or index files, and computes no vectors.

## Features

- A search finds what was typed, ignoring case, diacritics and `-`/`_`, and ranks a match by
  where it sits: the whole field, a phrase, the start of a word, inside a word
- Space-separated words must all match; comma-separated terms are alternatives; a quoted term is
  an exact phrase
- A type becomes searchable by listing its strings, filename first (`Searchable`)
- Structured criteria (`SearchCriteria`) built in code or parsed from typed text with `AND`, `OR`
  and `NOT`, against a field vocabulary the caller supplies
- Find and replace over plain text (`TextReplacer`)
- Widening of a query to singulars and to related words within a vocabulary (`SynonymExpander`),
  each ranked below what was typed
- Correction of a typed word to the nearest words a library holds (`SearchVocabularyIndex`)
- Completion of the word being typed (`SearchCompletionContext`) from the words and phrases a
  library holds (`SearchSuggestionIndex`) and the names of searchable fields, written so that the
  completed text reads back as the word, phrase or field offered
- A search request can carry a reference (files, or a place) as well as text and criteria
- Similarity vectors, the protocols a model's media and text halves conform to, and a brute-force
  cosine top-K index over half-precision rows (`SimilarityIndex`)
- Content keywords: a bundled list of common words, encoded once by a model's text half and
  cached, and the words of it a file's vector scores at or above a calibrated floor

## Concurrency

Swift 6 language mode with strict concurrency checking. Requests, criteria, `Searchable` types and
`SimilarityIndex` are `Sendable` values, so matching and ranking run on any task, off the main
actor. `SimilarityIndex` searches synchronously and checks cancellation between chunks of rows,
throwing `CancellationError`. An element's search value is built on first read under a lock and
shared by its copies; two racing first reads may both build it. `SearchPlaylistResolver` is
`@MainActor`, and a later call supersedes a read still in flight.

## About

[Spongefork](https://spongefork.com) is a small software studio in Portland, Oregon. Founded in [1999](https://spongefork.com/history/) by musician and developer [Ryan Francesconi](https://ryanfrancesconi.com/), Spongefork began as a live audio improvisation instrument of the same name. From 2026, it returns as a home for media tools and experiments for anyone curating collections of sound, photos or video. Alongside the apps, Spongefork shares open source components on [GitHub](https://github.com/ryanfrancesconi).
