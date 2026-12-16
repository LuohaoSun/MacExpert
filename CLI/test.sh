#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
out="$PWD/build/tests/copy"
mkdir -p "$out"
flags=(-swift-version 5 -target arm64-apple-macosx15.0 -parse-as-library)
xcrun swiftc "${flags[@]}" -D COPY_TESTING CLI/*.swift -o "$out/copy"
xcrun swiftc "${flags[@]}" CLI/Tests/Readback.swift -o "$out/check"
/bin/zsh -n CLI/_copy
export COPY_TEST_BOARD="MacExpert-Testing-$(uuidgen)"
tmp=$(mktemp -d "$out/case.XXXXXXXX")
cleanup() {
  "$out/check" release
  if [[ "${tmp:A}" == "$tmp" && "$tmp" == "$out"/case.* ]]; then
    rm -rf -- "${tmp:?}"
  fi
}
trap cleanup EXIT
cd "$tmp"
mkdir input
printf '原文' > 'input/中文 文本.txt'
printf '第二项' > input/second
printf '保留' > second
printf '\0' > binary
printf '部分下载' > input/unfinished.part
"$out/copy" --help >/dev/null
"$out/copy" --version
"$out/copy" 'input/中文 文本.txt' input/second
"$out/check" files 'input/中文 文本.txt' input/second
"$out/copy" --paste
cmp 'input/中文 文本.txt' '中文 文本.txt'
cmp input/second 'second copy'
"$out/copy" input/second --paste
cmp input/second 'second copy 2'
[[ $(<second) == '保留' ]]
"$out/copy" -t 'input/中文 文本.txt'
"$out/check" text '原文'
printf '管道文本' | "$out/copy"
"$out/check" text '管道文本'
reject() {
  if "$out/copy" "$@" 2>/dev/null; then echo "应拒绝 $*" >&2; exit 1; fi
  "$out/check" text '管道文本'
}
reject --invalid
reject --clear input/second
reject input/second missing
reject -t binary
reject -r 0 --folders ./input
reject -r --folders unknown
reject -t --paste input/second
"$out/copy" -r 3 --folders ./input
"$out/check" count 2
"$out/copy" -r 5m --folders ./input
"$out/check" count 2
"$out/copy" --clear
"$out/check" count 0
echo '✅ copy 隔离剪贴板、文件、管道、时间范围、冲突与错误处理测试通过'
