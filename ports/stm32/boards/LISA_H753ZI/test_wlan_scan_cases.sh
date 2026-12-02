#!/bin/bash

BOARD_DIR="$(cd "$(dirname "$0")" && pwd)"
MPY_ROOT="$(cd "$BOARD_DIR/../../../.." && pwd)"
BUILD_DIR="$MPY_ROOT/ports/stm32/build-LISA_H753ZI"

log() {
    echo "[$(date '+%H:%M:%S')] $*"
}

get_firmware_size() {
    if [ -f "$BUILD_DIR/firmware.bin" ]; then
        stat -c %s "$BUILD_DIR/firmware.bin"
    elif [ -f "$BUILD_DIR/firmware.elf" ]; then
        size "$BUILD_DIR/firmware.elf" 2>/dev/null | tail -1 | awk '{print $3}'
    else
        echo "0"
    fi
}

run_case() {
    local fw_included="$1"
    local fw_loader="$2"
    local expect_build_fail="${3:-0}"
    local case_name="Case_${fw_included}_${fw_loader}"

    log "========================================"
    log "Starting $case_name (FW_INCLUDED=$fw_included, FW_LOADER=$fw_loader)"
    log "========================================"

    # Update mpconfigboard.h
    sed -i "s/^#define CYW43_FIRMWARE_INCLUDED.*/#define CYW43_FIRMWARE_INCLUDED     ($fw_included)/" "$BOARD_DIR/mpconfigboard.h"
    sed -i "s/^#define CYW43_FIRMWARE_LOADER.*/#define CYW43_FIRMWARE_LOADER       ($fw_loader)/" "$BOARD_DIR/mpconfigboard.h"

    log "Building..."
    local build_output
    build_output=$(cd "$MPY_ROOT/ports/stm32" && make BOARD=LISA_H753ZI clean > /dev/null 2>&1 && make BOARD=LISA_H753ZI CYW43_VERBOSE_DEBUG=0 -j all 2>&1)
    local build_rc=$?

    if [ "$expect_build_fail" -eq 1 ]; then
        if [ $build_rc -eq 0 ]; then
            log "FAIL: Build should have failed but succeeded"
            return 1
        fi
        if echo "$build_output" | grep -qi "#error"; then
            log "PASS: $case_name build failed as expected with #error"
            return 0
        else
            log "FAIL: Build failed but no #error found"
            echo "$build_output" | tail -20
            return 1
        fi
    fi

    if [ $build_rc -ne 0 ]; then
        log "FAIL: Build failed"
        echo "$build_output" | tail -20
        return 1
    fi

    local fw_size
    fw_size=$(get_firmware_size)
    log "Firmware size: $fw_size bytes"

    log "Deploying..."
    if ! (cd "$MPY_ROOT/ports/stm32" && make BOARD=LISA_H753ZI deploy-openocd 2>&1 | tail -10); then
        log "FAIL: Deploy failed"
        return 1
    fi

    log "Running WLAN scan test..."
    if ! python3 "$MPY_ROOT/tools/mpremote/mpremote.py" run "$MPY_ROOT/ports/stm32/boards/LISA_H753ZI/test_wlan_scan.py" 2>&1 | tee /tmp/micropython_test_output.log; then
        log "FAIL: WLAN scan test failed"
        return 1
    fi

    if grep -qi "scan complete\|success\|ok" /tmp/micropython_test_output.log 2>/dev/null; then
        log "PASS: $case_name completed successfully"
        echo "$fw_size"
        return 0
    else
        log "FAIL: $case_name test output did not indicate success"
        echo "$fw_size"
        return 1
    fi
}

log "Starting CYW43 firmware loading test suite"

output=$(run_case 1 1)
case1_result=$?
case1_size=$(echo "$output" | tail -1)

output=$(run_case 0 1)
case2_result=$?
case2_size=$(echo "$output" | tail -1)

output=$(run_case 1 0)
case3_result=$?
case3_size=$(echo "$output" | tail -1)

output=$(run_case 0 0 1)
case4_result=$?

log "========================================"
log "Test Suite Summary"
log "========================================"
log "Case 1 (FW_INCLUDED=1, FW_LOADER=1, size=${case1_size:-?}): $([ $case1_result -eq 0 ] && echo 'PASS' || echo 'FAIL')"
log "Case 2 (FW_INCLUDED=0, FW_LOADER=1, size=${case2_size:-?}): $([ $case2_result -eq 0 ] && echo 'PASS' || echo 'FAIL')"
log "Case 3 (FW_INCLUDED=1, FW_LOADER=0, size=${case3_size:-?}): $([ $case3_result -eq 0 ] && echo 'PASS' || echo 'FAIL')"
log "Case 4 (FW_INCLUDED=0, FW_LOADER=0): $([ $case4_result -eq 0 ] && echo 'PASS (build-time #error)' || echo 'FAIL')"
log "========================================"

exit 0
