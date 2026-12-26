#!/bin/bash
# In ảnh bấm thử vào log dạng base64.
# Repo công khai nên ai cũng xem được các ảnh này: chỉ dùng số bịa và vị trí giả lập, không dùng dữ liệu thật.
set -euo pipefail

for png in /tmp/anh/*.png; do
  [ -e "$png" ] || continue
  jpg="${png%.png}.jpg"
  sips -Z 1000 -s format jpeg -s formatOptions 55 "$png" --out "$jpg" > /dev/null
  echo "ANH-BAT-DAU $(basename "$png" .png)"
  base64 -b 200 -i "$jpg"
  echo "ANH-HET"
done
