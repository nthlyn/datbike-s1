#!/bin/bash
# Bấm thử app trên iPhone giả lập (UITests), rồi in ảnh từng bước vào log dạng base64.
# Repo công khai nên ai cũng xem được các ảnh này: chỉ dùng số bịa và vị trí giả lập, không dùng dữ liệu thật.
set -euo pipefail

phone=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
runtimes = json.load(sys.stdin)["devices"]
phones = [(name, d["name"], d["udid"]) for name, ds in runtimes.items() if "iOS-26" in name
          for d in ds if d["name"].startswith("iPhone 17") and "Max" not in d["name"]]
print(sorted(phones)[-1][2])')
xcrun simctl boot "$phone"
xcrun simctl bootstatus "$phone" -b > /dev/null
xcrun simctl location "$phone" set 10.7769,106.7009

# Lời nhắn commit có tên bài thì chỉ chạy các bài đó, sau bài mở lần đầu (bài đó bấm cho phép vị trí).
only=()
for name in $(grep -oE '\[bấm thử [^]]*\]' <<< "${MESSAGE:-}" | grep -oE 'test[A-Za-z0-9]+' || true); do
  only+=("-only-testing:DatBikeUITests/BamThuTests/$name")
done
[ ${#only[@]} -eq 0 ] || only+=("-only-testing:DatBikeUITests/BamThuTests/test1MoLanDau")

# Bài nào kẹt quá 4 phút thì bỏ qua bài đó. Cả loạt quá 17 phút thì dừng, để còn giờ in ảnh ra log.
(sleep 1020 && echo "QUA-GIO" && pkill -INT xcodebuild) &
watchdog=$!
results="error:|Test Case .*(started|passed|failed)|\*\* TEST"
set +e
xcodebuild test ${only[@]+"${only[@]}"} \
  -project DatBike.xcodeproj -scheme DatBike -configuration Debug \
  -destination "id=$phone" -derivedDataPath build-sim -parallel-testing-enabled NO \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 240 -maximum-test-execution-time-allowance 240 \
  2>&1 | tee "$RUNNER_TEMP/bam-thu.log" | grep --line-buffered -E "$results"
status=${PIPESTATUS[0]}
kill "$watchdog" 2> /dev/null
set -e
grep -qE "$results" "$RUNNER_TEMP/bam-thu.log" || tail -60 "$RUNNER_TEMP/bam-thu.log"
grep -A 120 "DANG-HIEN" "$RUNNER_TEMP/bam-thu.log" | cut -c1-200 || true

# App đã nói những câu nào, lúc nào.
xcrun simctl spawn "$phone" log show --last 10m --style compact --predicate 'category == "giong"' \
  | grep -o '[0-9:.]* .*GIONG.*' | sed 's/ Df .*GIONG/ GIONG/' | cut -c1-250 || true

# App bị văng thì in lý do và chỗ văng.
xcrun simctl spawn "$phone" log show --last 6m --style compact \
  --predicate 'process == "DatBike" AND eventMessage CONTAINS "Terminating app"' | cut -c1-400 | tail -5
python3 - ~/Library/Logs/DiagnosticReports/DatBike*.ips <<'PY'
import json, os, sys
for path in sys.argv[1:]:
    if not os.path.exists(path): continue
    report = json.loads(open(path).read().split("\n", 1)[1])
    print("VANG", os.path.basename(path), report.get("exception"), report.get("termination"), report.get("asi"))
    images = report["usedImages"]
    def show(frames):
        for f in frames[:30]:
            print("   ", images[f["imageIndex"]].get("name"), f.get("symbol"), f.get("sourceFile", ""), f.get("sourceLine", ""))
    if report.get("lastExceptionBacktrace"):
        print("  ngoại lệ:"); show(report["lastExceptionBacktrace"])
    print("  luồng văng:"); show(report["threads"][report["faultingThread"]]["frames"])
PY

for png in /tmp/anh/*.png; do
  [ -e "$png" ] || continue
  jpg="${png%.png}.jpg"
  sips -Z 1000 -s format jpeg -s formatOptions 55 "$png" --out "$jpg" > /dev/null
  echo "ANH-BAT-DAU $(basename "$png" .png)"
  base64 -b 200 -i "$jpg"
  echo "ANH-HET"
done
exit "$status"
