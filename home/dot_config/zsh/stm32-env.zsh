# Optional STM32CubeCLT environment. No subprocesses or hardware access at startup.
# An explicit project selection wins; otherwise use the newest installed CLT.
() {
    emulate -L zsh
    local root entry
    local -a candidates host_paths vendor_paths
    if [[ -z "${STM32_CUBE_CLT:-}" ]]; then
        candidates=(/opt/ST/STM32CubeCLT_*(N/nOn) /opt/st/stm32cubeclt_*(N/nOn))
        for root in "${candidates[@]}"; do
            if [[ -x "$root/GNU-tools-for-STM32/bin/arm-none-eabi-gcc" &&
                  -x "$root/STM32CubeProgrammer/bin/STM32_Programmer_CLI" ]]; then
                export STM32_CUBE_CLT="$root"
                break
            fi
        done
    fi
    [[ -n "${STM32_CUBE_CLT:-}" ]] || return 0
    [[ -d "$STM32_CUBE_CLT/GNU-tools-for-STM32/bin" ||
       -d "$STM32_CUBE_CLT/STM32CubeProgrammer/bin" ||
       -d "$STM32_CUBE_CLT/STLink-gdb-server/bin" ]] || return 0
    typeset -gU path
    # The ST macOS installer prepends its entire suite to /etc/paths, including
    # CMake/Ninja/Make/Clang. Keep those fallbacks behind host/project tools.
    # Do not edit /etc/paths or rewrite unrelated project shims.
    for entry in "${path[@]}"; do
        case "$entry" in
            /opt/ST/STM32CubeCLT_*|/opt/st/stm32cubeclt_*|"$STM32_CUBE_CLT"|"$STM32_CUBE_CLT"/*)
                vendor_paths+=("$entry") ;;
            *) host_paths+=("$entry") ;;
        esac
    done
    path=("${host_paths[@]}")
    # Append only the ST tools: preserve project shims and the host CMake/Ninja.
    # The stm32 executable uses the selected CLT directly, independent of PATH.
    for entry in "$STM32_CUBE_CLT/GNU-tools-for-STM32/bin" \
                 "$STM32_CUBE_CLT/STM32CubeProgrammer/bin" \
                 "$STM32_CUBE_CLT/STLink-gdb-server/bin"; do
        [[ ! -d "$entry" ]] || path+=("$entry")
    done
    path+=("${vendor_paths[@]}")
    export PATH
}
