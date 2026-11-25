#!/usr/bin/env bash
# Smoke test: drives a running preview with the Playwright CLI. Usage: smoke.sh [base_url]
set -euo pipefail

BASE="${1:-http://127.0.0.1:8742}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCENARIOS="$HERE/../src/mocks/scenarios"
BANNER="PREVIEW, NOT LIVE"
NOTHING="Preview: nothing was executed"
FAILED=0

# The CLI writes its output files into the working directory; keep them out of the repo.
WORK="$(mktemp -d)"
cd "$WORK"
pw() { playwright-cli -s=smoke "$@"; }
trap 'pw close >/dev/null 2>&1 || true; rm -rf "$WORK"' EXIT

# Runs a JS function in the page and prints its raw value without JSON string quotes.
val() { pw --raw eval "$1" 2>&1 | tr -d '"'; }

expect_eq() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got '$2', expected '$3'"; FAILED=1; fi
}

# Loads a fresh page: reload drops any state left by the previous route.
load() { pw goto "$BASE/$1" >/dev/null; pw reload >/dev/null; }

# eval awaits a returned Promise (verified on playwright-cli 0.1.24).
wait_done() {
  val '() => new Promise((resolve) => {
    const end = Date.now() + 15000;
    const tick = () => document.body.dataset.scenarioDone === "true" ? resolve("done") : Date.now() > end ? resolve("timeout") : setTimeout(tick, 50);
    tick();
  })'
}

pw close >/dev/null 2>&1 || true
pw open --browser chromium "$BASE/" >/dev/null
pw resize 1440 900 >/dev/null

echo "== 1. scenarios: panel count and Sample data stamp"
EXPECTED="$(node -e '
const fs = require("fs"), dir = process.argv[1];
for (const f of fs.readdirSync(dir).sort()) {
  const s = JSON.parse(fs.readFileSync(dir + "/" + f, "utf8"));
  const boards = s.script.filter((x) => x.board);
  console.log(s.id, boards.length ? boards[boards.length - 1].board.length : 0);
}' "$SCENARIOS")"
FILES="$(find "$SCENARIOS" -maxdepth 1 -name '*.json' | wc -l | tr -d ' ')"
expect_eq "1 scenario list matches the files" "$(printf '%s\n' "$EXPECTED" | grep -c .)" "$FILES"
[ "$FILES" -gt 0 ] || { echo "FAIL 1 no scenario files"; exit 1; }
while read -r id count; do
  load "#/board?scenario=$id&instant=1"
  expect_eq "1 $id finished" "$(wait_done)" "done"
  expect_eq "1 $id panels" "$(val '() => document.querySelectorAll("[data-widget-id]").length')" "$count"
  expect_eq "1 $id sample stamp" "$(val '() => [...document.querySelectorAll("[data-widget-id]")].every((p) => p.textContent.includes("Sample data"))')" "true"
done <<< "$EXPECTED"

echo "== 2. network: only the preview origin"
REQUESTS="$(pw requests --static --all)"
URLS="$(printf '%s\n' "$REQUESTS" | grep -oE 'https?://[^ )]+' || true)"
expect_eq "2 at least one request to $BASE listed" "$([ "$(printf '%s\n' "$URLS" | grep -cF "$BASE/" || true)" -gt 0 ] && echo yes || echo no)" "yes"
OFFENDERS="$(printf '%s\n' "$URLS" | grep -vF "$BASE/" || true)"
expect_eq "2 requests stay on $BASE" "${OFFENDERS:-none}" "none"

echo "== 3. layout at 1440 and 900"
for id in edge-caps edge-board-full; do
  for w in 1440 900; do
    pw resize "$w" 800 >/dev/null
    load "#/board?scenario=$id&instant=1"
    wait_done >/dev/null
    expect_eq "3 $id@$w page width" "$(val '() => document.documentElement.scrollWidth <= innerWidth')" "true"
    expect_eq "3 $id@$w widgets fit" "$(val '() => [...document.querySelectorAll("[data-widget-id]")].every((w) => w.scrollWidth <= w.clientWidth + 1)')" "true"
    sel=".core-full"
    expect_eq "3 $id@$w core visible ($sel)" "$(val "() => [...document.querySelectorAll('$sel')].some((e) => e.getBoundingClientRect().width > 0 && getComputedStyle(e).display !== 'none' && e.offsetParent !== null)")" "true"
  done
done
pw resize 1440 900 >/dev/null

echo "== 3b. core stays fixed while the board fills"
core_rect() { val '() => { const r = document.querySelector(".core-full").getBoundingClientRect(); return [r.x, r.y, r.width, r.height].join(","); }'; }
for id in focus-today state-empty-board; do
  load "#/board?scenario=$id"
  before="$(core_rect)"
  wait_done >/dev/null
  expect_eq "3b $id core rect before and after the board step" "$(core_rect)" "$before"
done

wide_board() {
  local W="$1" H="$2"
  echo "== 3c. full board fits ${W}x${H} without page scroll, core fixed"
  pw resize "$W" "$H" >/dev/null
load "#/board?scenario=edge-board-full"
before="$(core_rect)"
wait_done >/dev/null
expect_eq "3c@${W}x${H} edge-board-full core rect before and after the board fills" "$(core_rect)" "$before"
load "#/board?scenario=edge-board-full&instant=1"
wait_done >/dev/null
expect_eq "3c@${W}x${H} edge-board-full two columns per side" "$(val '() => getComputedStyle(document.querySelector(".board-col")).gridTemplateColumns.split(" ").length')" "2"
expect_eq "3c@${W}x${H} edge-board-full no column scroll" "$(val '() => [...document.querySelectorAll(".board-col")].every((c) => c.scrollHeight <= c.clientHeight)')" "true"
expect_eq "3c@${W}x${H} edge-board-full has 12 panels" "$(val '() => document.querySelectorAll("[data-widget-id]").length')" "12"
expect_eq "3c@${W}x${H} edge-board-full no page scroll" "$(val '() => document.documentElement.scrollHeight <= document.documentElement.clientHeight && document.documentElement.scrollWidth <= innerWidth')" "true"
expect_eq "3c@${W}x${H} edge-board-full every panel inside the viewport" "$(val '() => [...document.querySelectorAll("[data-widget-id]")].every((p) => { const r = p.getBoundingClientRect(); return r.top >= 0 && r.left >= 0 && r.bottom <= innerHeight && r.right <= innerWidth; })')" "true"
full_core="$(core_rect)"
# The item may overflow by the 4px corner brackets; the body must not hide anything.
expect_eq "3c@${W}x${H} edge-board-full no clipped panel content" "$(val '() => [...document.querySelectorAll(".board-item")].every((i) => i.scrollHeight <= i.clientHeight + 5) && [...document.querySelectorAll(".board-item .hud-body")].every((b) => b.scrollHeight <= b.clientHeight + 1)')" "true"
expect_eq "3c@${W}x${H} edge-board-full no horizontal column scroll" "$(val '() => [...document.querySelectorAll(".board-col")].every((c) => c.scrollWidth <= c.clientWidth)')" "true"
# Six or fewer panels: one narrow column per side. The scenarios have at most 4, so discussion (4) stands in for the 6 boundary, which tests/Board.test.tsx covers.
load "#/board?scenario=discussion&instant=1"
wait_done >/dev/null
expect_eq "3c@${W}x${H} discussion one column per side" "$(val '() => [...document.querySelectorAll(".board-col")].map((c) => getComputedStyle(c).gridTemplateColumns.split(" ").length).join(",")')" "1,1"
expect_eq "3c@${W}x${H} discussion columns are narrow (under 30% of the board each)" "$(val '() => { const b = document.querySelector(".board").getBoundingClientRect().width; return [...document.querySelectorAll(".board-col")].every((c) => c.getBoundingClientRect().width < b * 0.3); }')" "true"
expect_eq "3c@${W}x${H} discussion no column scroll" "$(val '() => [...document.querySelectorAll(".board-col")].every((c) => c.scrollHeight <= c.clientHeight)')" "true"
expect_eq "3c@${W}x${H} discussion no page scroll" "$(val '() => document.documentElement.scrollHeight <= document.documentElement.clientHeight && document.documentElement.scrollWidth <= innerWidth')" "true"
expect_eq "3c@${W}x${H} discussion every panel inside the viewport" "$(val '() => [...document.querySelectorAll("[data-widget-id]")].every((p) => { const r = p.getBoundingClientRect(); return r.top >= 0 && r.left >= 0 && r.bottom <= innerHeight && r.right <= innerWidth; })')" "true"
expect_eq "3c@${W}x${H} core rect is the same with one and two columns" "$(core_rect)" "$full_core"
}
wide_board 1920 950
wide_board 3840 2000
pw resize 1440 900 >/dev/null
load "#/board?scenario=focus-today&instant=1"
wait_done >/dev/null
expect_eq "3c focus-today@1440 no column scroll" "$(val '() => [...document.querySelectorAll(".board-col")].every((c) => c.scrollHeight <= c.clientHeight)')" "true"

echo "== 3d. tablet board at 768x1024: core left of the widgets, sticky"
pw resize 768 1024 >/dev/null
load "#/board?scenario=edge-board-full&instant=1"
wait_done >/dev/null
expect_eq "3d core is left of every widget" "$(val '() => { const c = document.querySelector(".core-full").getBoundingClientRect(); return [...document.querySelectorAll("[data-widget-id]")].every((p) => p.getBoundingClientRect().left >= c.right); }')" "true"
expect_eq "3d one widget column" "$(val '() => new Set([...document.querySelectorAll("[data-widget-id]")].map((p) => Math.round(p.getBoundingClientRect().left))).size')" "1"
expect_eq "3d page scrolls vertically" "$(val '() => document.documentElement.scrollHeight > innerHeight')" "true"
val '() => { window.scrollTo(0, document.documentElement.scrollHeight); return "scrolled"; }' >/dev/null
expect_eq "3d core stays in view after scrolling" "$(val '() => new Promise((r) => setTimeout(() => { const c = document.querySelector(".core-full").getBoundingClientRect(); r(scrollY > 0 && c.top >= 0 && c.bottom <= innerHeight); }, 200))')" "true"

echo "== 3e. every view fits at 768x1024, 1100x720, 1920x950, 3840x2000 (list views filled by focus-today)"
# Waits for a concrete element instead of the scenario flag, which only the board waits on.
wait_sel() {
  val "() => new Promise((resolve) => {
    const end = Date.now() + 15000;
    const tick = () => document.querySelector('$1') ? resolve('found') : Date.now() > end ? resolve('timeout') : setTimeout(tick, 50);
    tick();
  })"
}
for size in "768 1024" "1100 720" "1920 950" "3840 2000"; do
  set -- $size
  pw resize "$1" "$2" >/dev/null
  for entry in "board:edge-board-full:[data-widget-id]" "approvals:focus-today:.proposal-item" "traces:focus-today:.span-row" "sessions:focus-today:.view table" "permissions:focus-today:.permission-evidence" "style-guide:focus-today:.sg-section"; do
    IFS=: read -r v sc sel <<< "$entry"
    load "#/$v?scenario=$sc&instant=1"
    if [ "$v" = board ]; then wait_done >/dev/null; else expect_eq "3e $v@$1x$2 content rendered" "$(wait_sel "$sel")" "found"; fi
    expect_eq "3e $v@$1x$2 no horizontal page scroll" "$(val '() => document.documentElement.scrollWidth <= innerWidth')" "true"
    expect_eq "3e $v@$1x$2 no element wider than the viewport" "$(val '() => [...document.querySelectorAll("body *")].filter((e) => e.getBoundingClientRect().width > innerWidth).length')" "0"
  done
done
pw resize 1440 900 >/dev/null

echo "== 3f. small laptop 1366x768: panels keep their height, each side scrolls on its own"
pw resize 1366 768 >/dev/null
load "#/board?scenario=edge-board-full&instant=1"
wait_done >/dev/null
expect_eq "3f no page scroll" "$(val '() => document.documentElement.scrollHeight <= document.documentElement.clientHeight')" "true"
expect_eq "3f no panel clips its content" "$(val '() => [...document.querySelectorAll(".board-item")].every((i) => i.scrollHeight <= i.clientHeight + 5) && [...document.querySelectorAll(".board-item .hud-body")].every((b) => b.scrollHeight <= b.clientHeight + 1)')" "true"
expect_eq "3f every side column scrolls" "$(val '() => [...document.querySelectorAll(".board-col")].every((c) => c.scrollHeight > c.clientHeight + 1 && ["auto", "scroll"].includes(getComputedStyle(c).overflowY))')" "true"
before="$(core_rect)"
expect_eq "3f a column scrolls to its end" "$(val '() => new Promise((r) => { const c = document.querySelector(".board-col"); c.scrollTop = c.scrollHeight; setTimeout(() => r(c.scrollTop > 0 && [...c.querySelectorAll(".board-item")].at(-1).getBoundingClientRect().bottom <= c.getBoundingClientRect().bottom + 8), 200); })')" "true"
expect_eq "3f core does not move while a column scrolls" "$(core_rect)" "$before"

echo "== 3g. wide screens: big root at 4K, no column overflow on 16:9 and ultrawide screens"
for size in "3840 2160" "2560 1440" "2560 1080" "3440 1440"; do
  set -- $size
  pw resize "$1" "$2" >/dev/null
  load "#/board?scenario=edge-board-full&instant=1"
  wait_done >/dev/null
  expect_eq "3g@$1x$2 no scroll anywhere" "$(val '() => document.documentElement.scrollHeight <= innerHeight && [...document.querySelectorAll(".board-col")].every((c) => c.scrollHeight <= c.clientHeight + 1)')" "true"
  expect_eq "3g@$1x$2 no clipped panel content" "$(val '() => document.querySelectorAll(".board-item .hud-body").length > 0 && [...document.querySelectorAll(".board-item .hud-body")].every((b) => b.scrollHeight <= b.clientHeight + 1)')" "true"
done
pw resize 3840 2160 >/dev/null
load "#/board?scenario=edge-board-full&instant=1"
wait_done >/dev/null
expect_eq "3g@3840x2160 root font size is at least 23px" "$(val '() => parseFloat(getComputedStyle(document.documentElement).fontSize) >= 23')" "true"

echo "== 3g2. browser zoom enlarges text on wide screens (viewport shrinks by the zoom, so rendered size is root times zoom)"
zoomed() { # width height zoom
  pw resize "$(( $1 * 100 / $3 ))" "$(( $2 * 100 / $3 ))" >/dev/null
  load "#/board?scenario=edge-board-full&instant=1"
  val "() => parseFloat(getComputedStyle(document.documentElement).fontSize) * $3 / 100"
}
for w in "2560 1440" "3840 2160"; do
  set -- $w
  base="$(zoomed "$1" "$2" 100)"
  for z in 125 200; do
    got="$(zoomed "$1" "$2" "$z")"
    expect_eq "3g2@$1x$2 zoom $z% renders larger text than 100% ($got px vs $base px)" "$(node -e "console.log(process.argv[1] > process.argv[2] * 1.05 ? 'larger' : 'same')" "$got" "$base")" "larger"
  done
done

echo "== 3h. chart ticks are at least 12px at 1100, 1500 and 1920"
for w in 1100 1500 1920; do
  pw resize "$w" 950 >/dev/null
  load "#/board?scenario=edge-board-full&instant=1"
  wait_done >/dev/null
  expect_eq "3h every chart tick size@$w" "$(val '() => { const texts = [...document.querySelectorAll(".chart-axes text")]; return texts.length > 0 && texts.every((t) => parseFloat(t.getAttribute("font-size")) * t.getScreenCTM().a >= 11.95); }')" "true"
done

echo "== 3i. chat: wide side panel keeps the core visible, tablet toggle never covers a panel"
pw resize 1920 950 >/dev/null
load "#/board?scenario=edge-board-full&instant=1"
wait_done >/dev/null
val '() => { document.querySelector(".chat-toggle").click(); return "opened"; }' >/dev/null
expect_eq "3i chat panel is open" "$(val '() => new Promise((r) => setTimeout(() => r(!!document.querySelector(".chat-drawer")), 200))')" "true"
expect_eq "3i core is fully visible and not covered by the chat panel" "$(val '() => { const c = document.querySelector(".core-full").getBoundingClientRect(); const d = document.querySelector(".chat-drawer").getBoundingClientRect(); return c.left >= 0 && c.right <= innerWidth && c.top >= 0 && c.bottom <= innerHeight && c.right <= d.left; }')" "true"
expect_eq "3i chat panel is about 28rem wide and starts under the top bar" "$(val '() => { const d = document.querySelector(".chat-drawer").getBoundingClientRect(); const t = document.querySelector(".topbar").getBoundingClientRect(); const rem = parseFloat(getComputedStyle(document.documentElement).fontSize); return Math.abs(d.width / rem - 28) < 1 && d.top >= t.bottom - 1; }')" "true"
expect_eq "3i focus is in the chat input and the covered page is inert" "$(val '() => document.activeElement === document.querySelector(".chat-input") && document.querySelector(".page-main").inert')" "true"
# Tab from the chat input must never land inside the board it covers.
pw press Tab >/dev/null
expect_eq "3i Tab from the chat input stays out of the board" "$(val '() => !document.querySelector(".board").contains(document.activeElement)')" "true"
pw press Shift+Tab >/dev/null
pw press Shift+Tab >/dev/null
expect_eq "3i Shift+Tab from the chat input stays out of the board" "$(val '() => !document.querySelector(".board").contains(document.activeElement)')" "true"
pw resize 1100 720 >/dev/null
load "#/board?scenario=edge-board-full&instant=1"
wait_done >/dev/null
val '() => { document.querySelector(".chat-toggle").click(); return "opened"; }' >/dev/null
expect_eq "3i@1100x720 core is fully visible and not covered by the chat panel" "$(val '() => new Promise((r) => setTimeout(() => { const c = document.querySelector(".core-full").getBoundingClientRect(); const d = document.querySelector(".chat-drawer").getBoundingClientRect(); r(c.left >= 0 && c.right <= innerWidth && c.right <= d.left); }, 200))')" "true"
pw resize 1366 768 >/dev/null
load "#/board?scenario=edge-board-full&instant=1"
wait_done >/dev/null
expect_eq "3i@1366x768 wide toggle covers no visible panel part with a column scrolled" "$(val '() => new Promise((r) => { document.querySelectorAll(".board-col").forEach((c) => { c.scrollTop = c.scrollHeight; }); setTimeout(() => { const t = document.querySelector(".chat-toggle").getBoundingClientRect(); const hit = (a, b) => a.left < b.right && a.right > b.left && a.top < b.bottom && a.bottom > b.top; r([...document.querySelectorAll("[data-widget-id]")].every((p) => { const col = p.closest(".board-col").getBoundingClientRect(); return !hit(p.getBoundingClientRect(), t) || !hit(col, t); })); }, 200); })')" "true"
pw resize 768 1024 >/dev/null
load "#/board?scenario=edge-board-full&instant=1"
wait_done >/dev/null
val '() => { window.scrollTo(0, document.documentElement.scrollHeight); return "bottom"; }' >/dev/null
expect_eq "3i tablet toggle covers no panel at the bottom of the page" "$(val '() => new Promise((r) => setTimeout(() => { const t = document.querySelector(".chat-toggle").getBoundingClientRect(); r([...document.querySelectorAll("[data-widget-id]")].every((p) => { const q = p.getBoundingClientRect(); return q.bottom <= t.top || q.top >= t.bottom || q.right <= t.left || q.left >= t.right; })); }, 200))')" "true"
val '() => { document.querySelector(".chat-toggle").click(); return "opened"; }' >/dev/null
expect_eq "3i tablet chat is a bottom sheet of at most 45vh" "$(val '() => new Promise((r) => setTimeout(() => { const d = document.querySelector(".chat-drawer").getBoundingClientRect(); r(d.height <= innerHeight * 0.45 + 1 && Math.round(d.width) === innerWidth && d.bottom <= innerHeight); }, 200))')" "true"
pw resize 1440 900 >/dev/null

echo "== 4. approvals, permissions, sessions: banner and actions"
banner() { expect_eq "4 $1 banner" "$(val '() => document.querySelector("[role=note]")?.textContent.trim()')" "$BANNER"; }
# click_expect <name> <button text or aria-label prefix> [pre-step eval]
click_expect() {
  local name="$1" label="$2" clicked
  expect_eq "4 $name starts without a result" "$(val "() => [...document.querySelectorAll('[role=status]')].some((s) => s.textContent.trim() === '$NOTHING')")" "false"
  clicked="$(val "() => { const b = [...document.querySelectorAll('button')].find((x) => (x.getAttribute('aria-label') ?? x.textContent).trim().startsWith('$label')); if (!b) return 'no button'; b.click(); return 'clicked'; }")"
  expect_eq "4 $name button found" "$clicked" "clicked"
  # React renders the result on the next tick.
  expect_eq "4 $name shows result" "$(val "() => new Promise((r) => setTimeout(() => r([...document.querySelectorAll('[role=status]')].some((s) => s.textContent.trim() === '$NOTHING')), 200))")" "true"
}
pick() { val "() => { document.querySelectorAll('.proposal-item')[$1].click(); return 'picked'; }" >/dev/null; }

load "#/approvals?scenario=focus-today&instant=1"; banner approvals
click_expect "approvals Approve" "Approve"
load "#/approvals?scenario=focus-today&instant=1"; pick 0; click_expect "approvals Reject" "Reject"
load "#/approvals?scenario=focus-today&instant=1"; pick 1; click_expect "approvals Open confirm page" "Open confirm page"

load "#/permissions?scenario=focus-today&instant=1"; banner permissions
pw fill "textarea" "Smoke test reason" >/dev/null
click_expect "permissions Deny" "Deny"
expect_eq "4 permissions has no allow control" "$(val '() => [...document.querySelectorAll("button,a,input,select,[role],[aria-label]")].some((e) => /allow/i.test(e.getAttribute("aria-label") ?? e.textContent ?? ""))')" "false"

load "#/sessions?scenario=focus-today&instant=1"; banner sessions
click_expect "sessions Cancel" "Cancel "
load "#/sessions?scenario=focus-today&instant=1"
pw fill "textarea" "Smoke test message" >/dev/null
click_expect "sessions Send" "Send"

echo "== 4b. permissions: Deny keeps its place across requests"
deny_box() { val '() => { const r = [...document.querySelectorAll("button")].find((b) => b.textContent.trim() === "Deny").getBoundingClientRect(); return [r.x, r.y, r.width, r.height].join(","); }'; }
for w in 1440 900; do
  pw resize "$w" 900 >/dev/null
  load "#/permissions?scenario=focus-today&instant=1"
  first="$(deny_box)"
  val '() => { [...document.querySelectorAll("button")].find((b) => b.textContent.trim() === "Next").click(); return "next"; }' >/dev/null
  expect_eq "4b permissions@$w second request is shown" "$(val '() => document.querySelector(".hud-title").textContent')" "Request 2 of 2"
  expect_eq "4b permissions@$w Deny box is identical across requests" "$(deny_box)" "$first"
done
pw resize 1440 900 >/dev/null

echo "== 5. style guide: core states and reduced motion"
load "#/style-guide"
for state in $(node -e 'console.log(require("fs").readFileSync(process.argv[1], "utf8").match(/CORE_STATES = \[([^\]]*)\]/)[1].match(/"[a-z_]+"/g).map((s) => s.slice(1, -1)).join(" "))' "$HERE/../src/chrome/coreStates.ts"); do
  expect_eq "5 core state $state" "$(val "() => { const r = document.querySelector('input[name=core-state][value=$state]'); r.click(); return r.checked && document.querySelector('.sg-core-stage .core').dataset.coreState === '$state'; }")" "true"
done
pw set-reduced-motion reduce >/dev/null
expect_eq "5 reduced motion ring duration" "$(val '() => getComputedStyle(document.querySelector(".core-ring")).animationDuration')" "0s"

echo "== 6. console: no errors"
CONSOLE="$(pw console error --all)" || { echo "FAIL 6 console command failed"; FAILED=1; }
expect_eq "6 console output is readable" "$(printf '%s\n' "$CONSOLE" | grep -c '^Total messages: ')" "1"
expect_eq "6 console errors" "$(printf '%s\n' "$CONSOLE" | grep -c '^\[ERROR\]' || true)" "0"
[ "$FAILED" = 0 ] || printf '%s\n' "$CONSOLE" | grep '^\[ERROR\]' || true

[ "$FAILED" = 0 ] && echo "SMOKE PASSED" || { echo "SMOKE FAILED"; exit 1; }
