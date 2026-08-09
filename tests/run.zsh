#!/usr/bin/env zsh
set -euo pipefail
thisdir=${0:A:h}
echo "Running zpredict tests"

echo "[TEST] history"
if zsh "$thisdir/test_history.zsh"; then
	echo "[PASS] history"
else
	echo "[FAIL] history"; exit 1
fi

echo "[TEST] ranking"
if zsh "$thisdir/test_ranking.zsh"; then
	echo "[PASS] ranking"
else
	echo "[FAIL] ranking"; exit 1
fi

echo "[TEST] regressions"
if zsh "$thisdir/test_regressions.zsh"; then
	echo "[PASS] regressions"
else
	echo "[FAIL] regressions"; exit 1
fi

echo "[TEST] inline"
if zsh "$thisdir/test_inline.zsh"; then
	echo "[PASS] inline"
else
	echo "[FAIL] inline"; exit 1
fi

echo "[TEST] views"
if zsh "$thisdir/test_views.zsh"; then
	echo "[PASS] views"
else
	echo "[FAIL] views"; exit 1
fi

echo "All tests passed"
