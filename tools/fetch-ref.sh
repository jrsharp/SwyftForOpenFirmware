#!/bin/sh
# Fetch the reference material this port is derived from (not checked in):
#   - Canon Cat v2.40 tForth source (archive.org item CAT240SC)
#   - "Technical Documentation for the Canon Cat Editor" (Sep 88), OCR text
#   - "tForth Manual" (Sep 88), PDF
#   - the network stack of FirmWorks' Open Firmware (MIT licence), for
#     the phone: the ofw/inet files of github.com/MitchBradley/openfirmware
set -e
cd "$(dirname "$0")/.."
mkdir -p ref/cat240 ref/doc
for f in A0SC240 A1SC240 B0SC240 B1SC240 C0SC240 C1SC240 TCMP240; do
  [ -s ref/cat240/$f.TXT ] || curl -fsSL -o ref/cat240/$f.TXT \
    "https://archive.org/download/CAT240SC/$f.TXT"
done
D=Technical_Documentation_for_the_Canon_Cat_Editor_Sep88_djvu.txt
[ -s ref/doc/$D ] || curl -fsSL -o ref/doc/$D \
  "https://archive.org/download/TechnicalDocumentationForTheCanonCatEditorSep88/$D"
M=tForth_Manual_Sep88.pdf
[ -s ref/doc/$M ] || curl -fsSL -o ref/doc/$M \
  "https://archive.org/download/tForthManual/$M"
W=https://raw.githubusercontent.com/MitchBradley/openfirmware/d1681c6293f6e6507295e6e2b1b3a971ced473cc/ofw/inet
mkdir -p ref/ofw/ofw/inet
for f in $(cat tools/inet-files); do
  [ -s ref/ofw/ofw/inet/$f.fth ] || curl -fsSL -o ref/ofw/ofw/inet/$f.fth "$W/$f.fth"
done
echo "reference material is in ref/"
