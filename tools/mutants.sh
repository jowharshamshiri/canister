#!/bin/bash
# Copyright 2026 The canister contributors
# SPDX-License-Identifier: Apache-2.0

# Shows that canister's tests find defects: breaks one thing in each of many copies of the can, and checks that the test
# named for it fails. The copies are packages of one build, which runs JOBS actions at a time (default 4).
#
#   tools/mutants.sh WORK [NAME...]
#
# WORK, which must not exist, gets the copies and the logs. NAMEs run only those mutants. The tests run with proofs off,
# since the proofs would refuse most of these defects before a test ran.

set -euo pipefail
root=$(dirname "$(dirname "$(realpath "$0")")")
[ $# -ge 1 ] || { echo "usage: $0 WORK [NAME...]" >&2; exit 2; }
[ ! -e "$1" ] || { echo "error: $1 exists" >&2; exit 1; }
mkdir -p "$1"
work=$(realpath "$1")
shift
only=" $* "
names=()
tests=()

# copy NAME: a package with the can's code, whose proofs are off.
copy() {
  mkdir "$work/$1"
  cp -r "$root/src" "$root/specs" "$root/proofs" "$work/$1/"
  sed -E 's/^(rattle_library|rattle_test)\($/&\n    proved = False,/' "$root/BUILD.bazel" > "$work/$1/BUILD.bazel"
}

# mutant NAME TEST FILE OLD NEW: OLD must be in FILE exactly once.
mutant() {
  local name=$1 test=$2 file=$3 old=$4 new=$5 source rest
  source=$(cat "$root/src/$file"; echo .)
  source=${source%.}
  rest=${source#*"$old"}
  [ "$rest" != "$source" ] || { echo "error: $name: $file has no such text" >&2; exit 1; }
  [ "${rest#*"$old"}" = "$rest" ] || { echo "error: $name: $file has that text more than once" >&2; exit 1; }
  grep -F "fn $test()" "$root/src/tests.rt" > /dev/null || { echo "error: $name: there is no test $test" >&2; exit 1; }
  [ "$only" = "  " ] || [[ $only == *" $name "* ]] || return 0
  names+=("$name")
  tests+=("$test")
  copy "$name"
  printf '%s' "${source/"$old"/"$new"}" > "$work/$name/src/$file"
}

cp "$root/MODULE.bazel" "$work/"
copy unbroken

# The text of a URL.
mutant trim-start what_surrounds_a_url_and_line_breaks_are_dropped text.rt "text[start] <= b' '" "text[start] == b' '"
mutant trim-end what_surrounds_a_url_and_line_breaks_are_dropped text.rt "text[end - 1] <= b' '" "text[end - 1] == b' '"
mutant fragment the_fragment_is_no_part_of_it text.rt "if byte == b'#' {" "if false {"
mutant tab what_surrounds_a_url_and_line_breaks_are_dropped text.rt "byte != b'\t' && " ""
mutant line-feed what_surrounds_a_url_and_line_breaks_are_dropped text.rt "byte != b'\n' && " ""
mutant carriage-return what_surrounds_a_url_and_line_breaks_are_dropped text.rt " && byte != b'\r'" ""
mutant scheme-short the_scheme_is_data_in_any_case text.rt "&& text[4] == b':'" ""
mutant scheme-case the_scheme_is_data_in_any_case text.rt "text[1].to_ascii_lowercase()" "text[1]"
mutant scheme-letter the_scheme_is_data_in_any_case text.rt "&& text[2].to_ascii_lowercase() == b't'" ""
mutant path a_mark_at_the_end_of_the_type_says_base64 text.rt "head.len() > 0 && head[0] == b'/'" "false"
mutant query a_mark_at_the_end_of_the_type_says_base64 text.rt "in_query = true;" "in_query = false;"
mutant before-query a_type_keeps_its_escapes_and_gets_those_of_a_url_parser text.rt "|| (at + 1 < head.len() && head[at + 1] == b'?')" ""
mutant control a_type_keeps_its_escapes_and_gets_those_of_a_url_parser text.rt "byte < b' ' || byte > b'~' || (in_query" "byte > b'~' || (in_query"
mutant delete a_type_keeps_its_escapes_and_gets_those_of_a_url_parser text.rt "byte > b'~' || (in_query" "byte > 0x7f || (in_query"
mutant tilde a_type_keeps_its_escapes_and_gets_those_of_a_url_parser text.rt "byte > b'~' || (in_query" "byte >= b'~' || (in_query"
mutant query-quote a_type_keeps_its_escapes_and_gets_those_of_a_url_parser text.rt "byte == b'\"' || byte == b'<'" "byte == b'<'"
mutant query-less a_type_keeps_its_escapes_and_gets_those_of_a_url_parser text.rt "byte == b'\"' || byte == b'<'" "byte == b'\"'"
mutant query-only a_type_keeps_its_escapes_and_gets_those_of_a_url_parser text.rt "(in_query && (byte" "(true && (byte"
mutant query-greater a_type_keeps_its_escapes_and_gets_those_of_a_url_parser text.rt "|| byte == b'>'" ""

# The mark.
mutant mark-case a_mark_at_the_end_of_the_type_says_base64 text.rt 'text.eq_ignore_ascii_case(b"base64")' 'text == b"base64"'
mutant mark-spaces a_mark_at_the_end_of_the_type_says_base64 text.rt "trim(&head[..head.len() - 6])" "&head[..head.len() - 6]"
mutant mark-semicolon a_mark_at_the_end_of_the_type_says_base64 text.rt "before[before.len() - 1] == b';'" "true"
mutant mark-kept a_mark_at_the_end_of_the_type_says_base64 text.rt "{ (head, false) }" "{ (before, false) }"

# Percent-encoding.
mutant digit-lower escapes_are_decoded_in_the_body percent.rt "byte - b'a' + 10" "byte - b'a'"
mutant digit-upper escapes_are_decoded_in_the_body percent.rt "byte - b'A' + 10" "byte - b'A'"
mutant digit-range escapes_are_decoded_in_the_body percent.rt "byte <= b'9'" "byte <= b':'"
mutant digit-order escapes_are_decoded_in_the_body percent.rt "Some(high * 16 + low)" "Some(low * 16 + high)"
mutant escape-digits a_type_keeps_its_escapes_and_gets_those_of_a_url_parser percent.rt "0123456789ABCDEF" "0123456789abcdef"

# Reading.
mutant plain a_type_that_is_none_is_plain_text data.rt 'b"text/plain;charset=US-ASCII"' 'b"text/plain"'
mutant parameters-alone a_type_that_is_none_is_plain_text data.rt "head.len() > 0 && head[0] == b';'" "false"
mutant type-unencoded a_type_keeps_its_escapes_and_gets_those_of_a_url_parser data.rt "text::encoded(&input[..comma])" "input[..comma].to_vec()"
mutant body-undecoded base64_is_the_forgiving_one_after_the_escapes data.rt "percent::decode(&input[comma + 1..])" "input[comma + 1..].to_vec()"
mutant strict base64_is_the_forgiving_one_after_the_escapes data.rt "basilisk::decode_forgiving(&body)" "basilisk::STANDARD.decode(&body)"
mutant wrong-base64 base64_is_the_forgiving_one_after_the_escapes data.rt "return Err(DataUrlError::InvalidBase64)" "body"
mutant wrong-scheme the_scheme_is_data_in_any_case data.rt "Err(DataUrlError::NotData)" "Err(DataUrlError::NoComma)"
mutant no-comma a_comma_ends_the_type data.rt "Err(DataUrlError::NoComma)" "Err(DataUrlError::NotData)"

# Writing.
mutant write-comma a_type_that_would_not_read_back_is_not_written text.rt "byte == b',' ||" ""
mutant write-hash a_type_that_would_not_read_back_is_not_written text.rt "byte == b'#' || byte == b'?'" "byte == b'?'"
mutant write-query a_type_that_would_not_read_back_is_not_written text.rt "|| byte == b'#' || byte == b'?'" "|| byte == b'#'"
mutant write-tab a_type_that_would_not_read_back_is_not_written text.rt "byte < b' ' || byte > b'~' || byte == b','" "byte > b'~' || byte == b','"
mutant write-high a_type_that_would_not_read_back_is_not_written text.rt "byte > b'~' || byte == b','" "byte == b','"
mutant write-alphabet what_is_written_reads_back data.rt "basilisk::STANDARD" "basilisk::URL_SAFE"
mutant write-mark what_is_written_reads_back data.rt '";base64,"' '","'
mutant message errors_can_be_printed error.rt '"no comma in a data: URL"' '"no colon in a data: URL"'

[ ${#names[@]} -gt 0 ] || { echo "error: no mutant has such a name" >&2; exit 1; }
status=0
(cd "$work" && "$root/tools/bazel.sh" test --keep_going --jobs="${JOBS:-4}" --test_output=errors //...) > "$work/build.log" 2>&1 || status=$?
(cd "$work" && "$root/tools/bazel.sh" shutdown)
log_of() { echo "$work/bazel-testlogs/$1/canister_test/test.log"; }

# Without a defect every test has to pass, or a failure would say nothing. Bazel's status is 3 when only tests fail.
[ "$status" = 3 ] || { echo "error: the build ended with $status and not with failed tests: see $work/build.log" >&2; exit 1; }
grep -E '^//unbroken:canister_test .*PASSED' "$work/build.log" > /dev/null ||
  { echo "error: the tests do not pass on the code as it is: see $work/build.log" >&2; exit 1; }

missed=0
for i in "${!names[@]}"; do
  name=${names[i]}
  test=${tests[i]}
  if grep -E "$test.*(FAILED|failed)|(FAILED|failed).*$test" "$(log_of "$name")" > /dev/null; then
    echo "found   $name: the test $test fails"
  else
    echo "MISSED  $name: the test $test does not fail: see $(log_of "$name")"
    missed=1
  fi
done
[ $missed = 0 ] || exit 1
echo "every defect was found: ${#names[@]}"
