#!/bin/bash
# Bấm thử app trên iPhone giả lập (UITests). Ảnh từng bước thì in-anh.sh in vào log sau.
# PART trên PARTS: máy thứ mấy trong tổng số máy chạy cùng lúc (1 hoặc 2 máy).
set -euo pipefail

say() { echo "$(date +%T) $*"; }
# Lệnh nào quá số giây cho phép thì dừng lệnh đó. macOS không có sẵn lệnh timeout.
limit() { perl -e 'alarm shift; exec @ARGV or die' "$@"; }

# Lời nhắn commit có tên bài thì chỉ chạy các bài đó, không có tên thì chạy hết.
# Cắt theo thứ tự chạy, vì có bài dùng lại đồ của bài liền trước. Máy nào cũng chạy bài mở lần đầu (bài đó bấm cho phép vị trí).
names=$(grep -oE '\[bấm thử [^]]*\]' <<< "${MESSAGE:-}" | grep -oE 'test[A-Za-z0-9]+' || true)
[ -n "$names" ] || names=$(grep -oE 'func test[A-Za-z0-9]+' UITests/BamThuTests.swift | cut -d' ' -f2)
names=$(grep -vx test1MoLanDau <<< "$names" | LC_ALL=C sort -u || true)
half=$((($(grep -c . <<< "$names") + ${PARTS:-1} - 1) / ${PARTS:-1}))
if [ "${PART:-1}" = 1 ]; then names=$(head -n "$half" <<< "$names"); else names=$(tail -n "+$((half + 1))" <<< "$names"); fi
[ -n "$names" ] || { echo "Phần này không có bài nào"; exit 0; }
only=("-only-testing:DatBikeUITests/BamThuTests/test1MoLanDau")
for name in $names; do only+=("-only-testing:DatBikeUITests/BamThuTests/$name"); done
say "Các bài: $(tr '\n' ' ' <<< "$names")"
[ -z "${DRY:-}" ] || exit 0

setup=(-project DatBike.xcodeproj -scheme DatBike -configuration Debug -derivedDataPath build-sim)
xcodebuild build-for-testing "${setup[@]}" -destination 'generic/platform=iOS Simulator' ARCHS=arm64 \
  > "$RUNNER_TEMP/build-sim.log" 2>&1 || { grep -E "error:" "$RUNNER_TEMP/build-sim.log" || tail -40 "$RUNNER_TEMP/build-sim.log"; exit 1; }
say "Build xong"

phone=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
runtimes = json.load(sys.stdin)["devices"]
phones = [(name, d["name"], d["udid"]) for name, ds in runtimes.items() if "iOS-26" in name
          for d in ds if d["name"].startswith("iPhone 17") and "Max" not in d["name"]]
print(sorted(phones)[-1][2])')
for try in 1 2; do
  limit 240 xcrun simctl bootstatus "$phone" -b > /dev/null && break
  say "iPhone giả lập khởi động quá lâu, tắt đi mở lại"
  limit 60 xcrun simctl shutdown "$phone" || true
done
say "iPhone giả lập đã mở"
xcrun simctl location "$phone" set 10.7769,106.7009

# Bài nào kẹt quá 4 phút thì bỏ qua bài đó. Cả loạt quá 13 phút thì dừng, để còn giờ in ảnh ra log.
(sleep 780 > /dev/null 2>&1; echo "QUA-GIO"; pkill -INT xcodebuild; sleep 30 > /dev/null 2>&1; pkill -KILL xcodebuild) &
watchdog=$!
results="CHON-FILE|error:|Test Case .*(started|passed|failed)|\*\* TEST"
log="$RUNNER_TEMP/bam-thu.log"
run() {
  xcodebuild test-without-building "$@" "${setup[@]}" \
    -destination "id=$phone" -parallel-testing-enabled NO \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 240 -maximum-test-execution-time-allowance 240 \
    2>&1 | tee "$log" | grep --line-buffered -E "$results"
  return "${PIPESTATUS[0]}"
}
# Từng bước đã bấm trước chỗ hỏng.
steps() { grep -E " t = +[0-9.]+s|error: -\[" "$log" | grep -B 40 "error: -\[" | cut -c1-200; }

set +e
run "${only[@]}"
status=$?
failed=$(grep -oE "BamThuTests test[A-Za-z0-9]+\]' failed" "$log" | grep -oE 'test[A-Za-z0-9]+' | sort -u)
if [ "$status" != 0 ] && [ -n "$failed" ]; then
  steps
  grep -A 200 "DANG-HIEN" "$log" | grep -E "StaticText|Button|Cell|Alert|Sheet" | cut -c1-160 | head -80
  for png in /tmp/anh/loi-*.png; do [ ! -e "$png" ] || mv "$png" "${png%.png}-lan-1.png"; done
  # iPhone giả lập mới mở có lúc chậm tới mức hỏng bài. Chạy lại riêng các bài đó, vẫn hỏng thì là lỗi thật.
  say "CHẠY LẠI: $(tr '\n' ' ' <<< "$failed")"
  again=()
  for name in $failed; do again+=("-only-testing:DatBikeUITests/BamThuTests/$name"); done
  run "${again[@]}"
  status=$?
  [ "$status" = 0 ] || steps
fi
kill "$watchdog" 2> /dev/null
set -e
grep -qE "$results" "$log" || tail -60 "$log"
grep -A 120 "DANG-HIEN" "$log" | cut -c1-200 || true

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

exit "$status"
