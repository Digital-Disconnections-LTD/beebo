#!/bin/bash
# Generate short test utterances locally with the macOS speech synthesizer.
set -euo pipefail
dir="${1:?provide a temporary output directory}"
mkdir -p "$dir"
generate() {
    say -v "$2" -o "$dir/$1.aiff" "$3"
    afconvert -f WAVE -d LEI16@16000 -c 1 "$dir/$1.aiff" "$dir/$1.wav"
}
generate en Samantha "Please send me the address when you get home. I will see you for dinner tonight."
generate es Mónica "Mándame la dirección cuando llegues a casa. Nos vemos esta noche."
generate meeting Samantha "Good morning, everyone. The prototype is ready. Please send your feedback before lunch on Thursday. We'll test the new microphones in the afternoon. Next week we can share the results and decide what to build next."
