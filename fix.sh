#!/usr/bin/env bash

set -e
mkdir -p out

for i in *.bmp
do
    magick $i -transparent magenta out/${i%.*}.png
done

cd out
optipng -o7 -strip all *.png
