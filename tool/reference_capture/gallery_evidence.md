# Package a matched Liquid UI gallery capture

The inputs are actual PNGs from `tool/compare_gallery.mjs`. Run on its output, not on an application source directory. Use Python 3 and Pillow. The name list must come from the pinned demo catalog.

```sh
python tool/reference_capture/gallery_evidence.py \
  /path/to/capture /path/to/Visual-Review \
  --reviews /path/to/verified-notes.json --followup /path/to/targeted-capture --final
```

Omit the optional `--reviews` and `--followup` if unavailable. Without `--final`, the tool reports partial coverage and emits complete sheets as captures arrive. Four profiles are expected: light/dark at 680×520 and 393×520, all DPR 1. Static and controlled desktop state pairs are counted separately; narrow static PNGs are not mobile device evidence.

`Visual-Review.html` works directly offline and embeds images; `Visual-Review.zip` contains `index.html`, raw full-resolution PNG pairs, contact sheets, a desktop-rest PDF, manifest, CSV and hashes. Archive membership is allowlisted: no full builds, upstream source trees or unrelated files are copied. Missing, incomplete and wrong-sized screenshots are never represented as a match. Each original and candidate is always mapped to the same viewport, with shared crops only on contact sheets. Optional later builds appear as separate follow-up rows, not replacements for frozen baseline data. Run `test_gallery_evidence.py` to check incomplete-pair and archive isolation behavior.
