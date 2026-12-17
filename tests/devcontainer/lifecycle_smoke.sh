#!/usr/bin/env bash

set -euo pipefail

fail() {
    echo "$1" >&2
    exit 1
}

assert_container_state() {
    local workspace_folder="${1:?container workspace folder is required}"
    local pass_name="${2:-unknown}"
    local user_name passwd_shell source_path status_output nvim_log bootstrap_binary bootstrap_receipt
    local mason_manifest mason_data_root mason_tool unique_count
    local -a mason_tools

    user_name="$(id -un)"
    [[ "$user_name" == "vscode" ]] || fail "Dev Container user is $user_name, expected vscode"
    [[ "$(id -u)" != "0" ]] || fail "Dev Container lifecycle is running as root"

    passwd_shell="$(getent passwd "$user_name" | cut -d: -f7)"
    [[ "$passwd_shell" == "/bin/zsh" ]] || fail "passwd login shell is $passwd_shell, expected /bin/zsh"
    [[ "${SHELL:-}" == "/bin/zsh" ]] || fail "SHELL is ${SHELL:-unset}, expected /bin/zsh"
    [[ "${CHEZMOI_PROFILE:-}" == "devcontainer" ]] || fail "CHEZMOI_PROFILE is not devcontainer"

    [[ "$(command -v brew)" == "/home/linuxbrew/.linuxbrew/bin/brew" ]] || fail "brew is not from Linuxbrew"
    [[ "${HOMEBREW_PREFIX:-}" == "/home/linuxbrew/.linuxbrew" ]] || fail "HOMEBREW_PREFIX is not Linuxbrew"
    bootstrap_binary="$HOME/.local/bin/chezmoi"
    bootstrap_receipt="$HOME/.local/bin/.chezmoi-provenance"
    [[ -x "$bootstrap_binary" && -f "$bootstrap_receipt" ]] || fail "verified chezmoi bootstrap artifacts are missing"
    grep -Fqx 'version=2.73.1' "$bootstrap_receipt" || fail "chezmoi bootstrap version receipt drifted"
    grep -Eq '^platform=linux/(amd64|arm64)$' "$bootstrap_receipt" || fail "chezmoi bootstrap platform receipt is invalid"
    [[ "$("$bootstrap_binary" --version)" == "chezmoi version v2.73.1,"* ]] || fail "chezmoi bootstrap binary version drifted"

    source_path="$(chezmoi source-path)"
    [[ "$source_path" == "$workspace_folder/home" ]] || fail "chezmoi source is $source_path"
    [[ "$(chezmoi data --format=json | jq -r '.machine_profile')" == "devcontainer" ]] || fail "chezmoi profile data is wrong"

    status_output="$(chezmoi status)"
    chezmoi verify
    status_output="$(chezmoi status)"
    [[ -z "$status_output" ]] || fail "chezmoi status is not clean: $status_output"

    [[ -z "${SSH_AUTH_SOCK:-}" ]] || fail "SSH_AUTH_SOCK leaked into the Dev Container"
    [[ -z "${OP_SSH_AUTH_SOCK:-}" ]] || fail "OP_SSH_AUTH_SOCK leaked into the Dev Container"
    if [[ -d "$HOME/.ssh" ]] && find "$HOME/.ssh" -type s -print -quit | grep . >/dev/null; then
        fail "An SSH agent socket was mounted under the container home"
    fi
    if [[ -d "$HOME/.ssh" ]] && find "$HOME/.ssh" -type f \( -name 'id_*' -o -name '*.pem' -o -name github_auth -o -name git_signing \) -print -quit | grep . >/dev/null; then
        fail "A host-style private key exists in the Dev Container"
    fi

    env -u HOMEBREW_PREFIX -u HOMEBREW_CELLAR -u HOMEBREW_REPOSITORY \
        PATH="/usr/bin:/bin" TERM="xterm-256color" \
        /bin/zsh -d -ic '
            [[ "$HOMEBREW_PREFIX" == "/home/linuxbrew/.linuxbrew" ]] || exit 41
            [[ "$commands[brew]" == "/home/linuxbrew/.linuxbrew/bin/brew" ]] || exit 42
            (( ${+functions[_brew]} )) || exit 43
            (( ${+functions[_zsh_autosuggest_start]} )) || exit 44
            (( ${+functions[_zsh_highlight]} )) || exit 45
            [[ "${(j/:/)path}" != *"/opt/homebrew"* ]] || exit 46
            [[ "${(j/:/)fpath}" != *"/opt/homebrew"* ]] || exit 47
        '

    cmp "$HOME/.config/nvim/lazy-lock.json" "$workspace_folder/home/dot_config/nvim/lazy-lock.json"
    bash "$workspace_folder/tests/brew/profile_smoke.sh" core || fail "Rust/core command ownership failed"

    mason_manifest="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/mason-tools.txt"
    mason_data_root="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/mason/packages"
    [[ -s "$mason_manifest" ]] || fail "Mason provisioning manifest is missing"
    mapfile -t mason_tools <"$mason_manifest"
    [[ "${#mason_tools[@]}" -eq 34 ]] || fail "Mason provisioning manifest is not 34/34 (tools + LSP servers)"
    unique_count="$(sort -u "$mason_manifest" | wc -l | tr -d ' ')"
    [[ "$unique_count" -eq "${#mason_tools[@]}" ]] || fail "Mason provisioning manifest contains duplicates"
    for mason_tool in "${mason_tools[@]}"; do
        [[ "$mason_tool" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || fail "Invalid Mason tool in manifest: $mason_tool"
        [[ -f "$mason_data_root/$mason_tool/mason-receipt.json" ]] || fail "Mason receipt is missing: $mason_tool"
    done
    printf 'Mason receipt observation %d/%d (%s)\n' "${#mason_tools[@]}" "${#mason_tools[@]}" "$pass_name"

    mkdir -p /tmp/dotfiles-lifecycle-logs
    nvim_log="/tmp/dotfiles-lifecycle-logs/$pass_name.log"
    (
        cd "$workspace_folder" || exit "$?"
        nvim --headless "+luafile tests/nvim/provision.lua" +qa || exit "$?"
        nvim --headless "+luafile tests/nvim/startup_policy.lua" +qa || exit "$?"
        nvim -u NONE -n -i NONE --headless "+set rtp^=$PWD/home/dot_config/nvim" \
            "+luafile tests/nvim/run_contract.lua" "tests/nvim/mason_recovery.lua" || exit "$?"
        nvim -u NONE -n -i NONE --headless "+set rtp^=$PWD/home/dot_config/nvim" \
            "+lua vim.g.dotfiles_contract_file = 'tests/nvim/python_workflow_contract.lua'" \
            "+luafile tests/nvim/run_contract.lua" || exit "$?"
        nvim -n --headless "+lua vim.g.dotfiles_contract_file = 'tests/nvim/smoke.lua'" \
            "+luafile tests/nvim/run_contract.lua" || exit "$?"
        for contract in cmake_test_debug zig_debug workflow_ui cmake_native_workflow task_output rust_workflow zig_workflow zig_build_workflow zig_build_boundaries zig_debug_concurrency zig_runner project_tools clangd_status editor_feedback rust_runnable_info rust_runnable_info_contract; do
            nvim -n --headless "+lua vim.g.dotfiles_contract_file = 'tests/nvim/$contract.lua'" \
                "+luafile tests/nvim/run_contract.lua" || exit "$?"
        done
        nvim -u NONE -n -i NONE --headless "+set rtp^=$PWD/home/dot_config/nvim" \
            "+lua vim.g.dotfiles_contract_file = 'tests/nvim/clangd_status_contract.lua'" "+luafile tests/nvim/run_contract.lua" || exit "$?"
        nvim -n --headless "+lua vim.g.dotfiles_contract_file = 'tests/nvim/rust_scope_contract.lua'" \
            "+luafile tests/nvim/run_contract.lua" || exit "$?"
        nvim -u NONE -n -i NONE --headless "+set rtp^=$PWD/home/dot_config/nvim" "+lua vim.g.dotfiles_contract_file = 'tests/nvim/rust_context_contract.lua'" "+luafile tests/nvim/run_contract.lua" || exit "$?"
        nvim -u NONE -n -i NONE --headless "+set rtp^=$PWD/home/dot_config/nvim" "+lua vim.g.dotfiles_contract_file = 'tests/nvim/rust_clients_contract.lua'" "+luafile tests/nvim/run_contract.lua" || exit "$?"
        nvim -u NONE -n -i NONE --headless "+set rtp^=$PWD/home/dot_config/nvim" "+lua vim.g.dotfiles_contract_file = 'tests/nvim/rust_neotest_contract.lua'" "+luafile tests/nvim/run_contract.lua" || exit "$?"
        workflow_deps="$(mktemp -d)" || exit "$?"
        uv pip install --no-config --no-python-downloads --python "$(command -v python3)" \
            --target "$workflow_deps" 'pytest==9.0.3' || exit "$?"
        XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}" \
            XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}" \
            DOTFILES_PYTHON_PACKAGES="$workflow_deps" bash tests/nvim/python_workflow.sh || exit "$?"
        nvim -n --headless "+luafile tests/nvim/run_contract.lua" "tests/nvim/completion_contract.lua" || exit "$?"
        nvim -u NONE -n -i NONE --headless "+luafile tests/nvim/run_contract.lua" \
            "tests/nvim/clangd_completion.lua" || exit "$?"
        python3 tests/nvim/comment_keys.py || exit "$?"
        nvim -n --headless "+lua vim.g.dotfiles_contract_file = 'tests/nvim/rust_toolchain.lua'" \
            "+luafile tests/nvim/run_contract.lua" || exit "$?"
        nvim -n --headless "+luafile tests/nvim/production_visual_runtime.lua" +qa || exit "$?"
        DOTFILES_STRICT_LSP=1 nvim -n --headless "+luafile tests/nvim/color_contract.lua" +qa || exit "$?"
        nvim -n --headless "+luafile tests/nvim/binding_evidence.lua" +qa || exit "$?"
        nvim -u NONE -i NONE --headless "+set rtp^=$PWD/home/dot_config/nvim" \
            "+luafile tests/nvim/run_contract.lua" "tests/nvim/python_provider_ownership_contract.lua" || exit "$?"
        DOTFILES_M2C_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}" \
            bash tests/nvim/python_provider_ownership.sh || exit "$?"
        bash tests/nvim/color/validate_fixtures.sh || exit "$?"
    ) >"$nvim_log" 2>&1 || {
        cat "$nvim_log" >&2
        fail "Neovim warm smoke failed"
    }
    grep -Fq "Neovim toolchain smoke tests passed" "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "Neovim warm smoke did not complete"
    }
    for marker in CMAKE_TEST_DEBUG_COMPLETE ZIG_DEBUG_COMPLETE WORKFLOW_UI_COMPLETE PYTHON_WORKFLOW_COMPLETE PYTHON_TERMINAL_COMPLETE CMAKE_NATIVE_WORKFLOW_COMPLETE TASK_OUTPUT_COMPLETE RUST_WORKFLOW_COMPLETE RUST_SCOPE_COMPLETE RUST_CONTEXT_COMPLETE RUST_CLIENTS_COMPLETE ZIG_WORKFLOW_COMPLETE ZIG_BUILD_WORKFLOW_COMPLETE ZIG_BUILD_BOUNDARIES_COMPLETE ZIG_DEBUG_CONCURRENCY_COMPLETE ZIG_RUNNER_COMPLETE RUST_NEOTEST_COMPLETE PROJECT_TOOLS_COMPLETE CLANGD_STATUS_COMPLETE CLANGD_STATUS_CONTRACT_COMPLETE EDITOR_FEEDBACK_COMPLETE RUST_RUNNABLE_INFO_COMPLETE RUST_RUNNABLE_INFO_CONTRACT_COMPLETE; do
        grep -Fq "$marker" "$nvim_log" || fail "Development workflow contract incomplete: $marker"
    done
    grep -Fq "Mason recovery contract passed:" "$nvim_log" || fail "Mason recovery contract did not complete"
    grep -Fq "Tier-2 Runtime Integration Contract passed cleanly." "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "Five-language runtime integration did not complete"
    }
    grep -Fq "Rust ownership runtime passed:" "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "Rust ownership runtime did not complete"
    }
    grep -Fq "Tree-sitter evidence parser provisioning 5/5: c,cpp,python,rust,zig" "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "Tree-sitter evidence parser provisioning did not complete"
    }
    grep -Fq "Completion interaction contract passed: LazyVim defaults, LuaSnip expansion, replacement plugin topology." "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "Completion interaction contract did not complete"
    }
    grep -Fq "Clangd completion contract passed:" "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "Clangd completion contract did not complete"
    }
    grep -Fq "Native comment key contract passed:" "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "Native comment key contract did not complete"
    }
    grep -Fq "M2A binding-topology evidence passed: 28/28 cases, 15/15 comparisons." "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "M2A binding-topology evidence did not complete"
    }
    grep -Fq "E alias identity observations passed: 14/14 cases; classification: PENDING." "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "Alias identity evidence did not complete"
    }
    grep -Fq "E value-binding observations passed: 13/13 new positions, 11/11 declaration/reference pairs; classification: PENDING." "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "Value-binding evidence did not complete"
    }
    grep -Fq "M2B static-data-member evidence passed: 7/7 cases; decision: RECLASSIFY STATIC DATA MEMBER TO DxMember" "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "M2B static-data-member classification evidence did not complete"
    }
    grep -Fq "M2B-B static-data-member behavior correction passed: 13/13 cases; decision: RECLASSIFY STATIC DATA MEMBER TO DxMember" "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "M2B-B static-data-member behavior correction did not complete"
    }
    grep -Fq "M2C-B explicit Python provider ownership passed." "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "M2C-B explicit provider-ownership evidence did not complete"
    }
    grep -Fq "M2C-B topology: installed pyright+ruff+ty; enabled/attached ruff+ty; semantic producer ty." "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "M2C-B provider topology did not close"
    }
    grep -Fq "M2C-B decision implemented: ADOPT TY AS INTERACTIVE SEMANTIC PROVIDER" "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "M2C-B provider-ownership decision was not implemented"
    }
    grep -Fq "E production visual runtime contract passed against actual Normal.bg #1A1B2A." "$nvim_log" || {
        cat "$nvim_log" >&2
        fail "E production visual runtime contract did not complete"
    }
    if grep -Eqi 'Package is already installing|^Installing tools:|^Updating tools:|MasonToolsUpdate' "$nvim_log"; then
        cat "$nvim_log" >&2
        fail "Neovim observation attempted a Mason install or update"
    fi

    status_output="$(chezmoi status)"
    [[ -z "$status_output" ]] || fail "Neovim changed chezmoi-managed state: $status_output"

    printf 'Dev Container state verification passed (%s)\n' "$pass_name"
}

if [[ "${1:-}" == "--inside" ]]; then
    assert_container_state "${2:?container workspace folder is required}" "${3:-unknown}"
    exit 0
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEVCONTAINER_BIN="${DEVCONTAINER_BIN:-$(command -v devcontainer || true)}"
TEST_ROOT="$(mktemp -d)"
WORKSPACE="$TEST_ROOT/dotfiles-lifecycle"
FIRST_LOG="$TEST_ROOT/devcontainer-up-first.log"
SECOND_LOG="$TEST_ROOT/devcontainer-up-second.log"

cleanup() {
    local status=$? container_id evidence_dir
    # Preserve the failing command's status even if collection or Docker cleanup fails.
    set +e
    if [[ "$status" -ne 0 ]]; then
        evidence_dir="${DOTFILES_CI_EVIDENCE_DIR:-$(mktemp -d)}"
        mkdir -p "$evidence_dir"
        python3 "$REPO_ROOT/tests/nvim/collect_evidence.py" --state "$TEST_ROOT/state" \
            --logs "$TEST_ROOT" --output "$evidence_dir/host" --status "$status"
    fi
    while IFS= read -r container_id; do
        [[ -n "$container_id" ]] || continue
        if [[ "$status" -ne 0 ]]; then
            # Export before deleting the container, including failed post-create installs.
            docker exec "$container_id" /home/linuxbrew/.linuxbrew/bin/python3 \
                /workspaces/dotfiles-lifecycle/tests/nvim/collect_evidence.py \
                --state /home/vscode/.local/state --logs /tmp/dotfiles-lifecycle-logs \
                --output /tmp/dotfiles-ci-export --status "$status" \
                >>"$evidence_dir/collection.log" 2>&1
            docker cp "$container_id:/tmp/dotfiles-ci-export" "$evidence_dir/container-$container_id" \
                >>"$evidence_dir/collection.log" 2>&1 || echo "Container evidence export failed: $container_id" >&2
        fi
        docker rm --force "$container_id" >/dev/null
    done < <(docker ps --all --quiet --filter "label=devcontainer.local_folder=$WORKSPACE" 2>/dev/null || true)
    rm -rf -- "$TEST_ROOT"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 143' TERM

[[ -n "$DEVCONTAINER_BIN" && -x "$DEVCONTAINER_BIN" ]] || fail "devcontainer CLI is unavailable"
command -v docker >/dev/null || fail "docker is unavailable"
command -v jq >/dev/null || fail "jq is unavailable"

if jq -e '[.. | strings | select(test("SSH_AUTH_SOCK|1[Pp]assword|proton-pass-ssh-agent|(^|/)\\.ssh(/|$)"))] | length > 0' \
    "$REPO_ROOT/.devcontainer/devcontainer.json" >/dev/null; then
    fail "devcontainer.json must not wire host credentials into the container"
fi

mkdir -p "$WORKSPACE"
(
    cd "$REPO_ROOT"
    tar --exclude='./.git' --exclude='./.cache' --exclude='./node_modules' -cf - .
) | tar -xf - -C "$WORKSPACE"

LOCK_SNAPSHOT="$TEST_ROOT/lazy-lock.snapshot.json"
cp "$WORKSPACE/home/dot_config/nvim/lazy-lock.json" "$LOCK_SNAPSHOT"

run_devcontainer() {
    env -u SSH_AUTH_SOCK -u OP_SSH_AUTH_SOCK -u GH_TOKEN -u GITHUB_TOKEN \
        "$DEVCONTAINER_BIN" "$@"
}

extract_result() {
    jq -Rsc '
        [split("\n")[] | try fromjson catch empty |
            select(.outcome? == "success" and .containerId?)] | last
    ' "$1"
}

log_line() {
    local log_file="${1:?log file is required}"
    local marker="${2:?log marker is required}"
    grep -nF "$marker" "$log_file" | tail -n 1 | cut -d: -f1 ||
        fail "Missing lifecycle marker: $marker ($log_file)"
}

run_devcontainer up --workspace-folder "$WORKSPACE" 2>&1 | tee "$FIRST_LOG"
START_LINE="$(log_line "$FIRST_LOG" 'Dev Container post-create start')"
ATTEMPT_LINE="$(log_line "$FIRST_LOG" 'post-create Neovim provisioning attempt')"
TOOLS_LINE="$(log_line "$FIRST_LOG" 'required tools complete: 34/34')"
PROVISION_LINE="$(log_line "$FIRST_LOG" 'post-create Neovim provisioning complete')"
POST_CREATE_LINE="$(log_line "$FIRST_LOG" 'Dev Container post-create complete')"
OUTCOME_LINE="$(log_line "$FIRST_LOG" '"outcome":"success"')"
if ! ((START_LINE < ATTEMPT_LINE && ATTEMPT_LINE < TOOLS_LINE && TOOLS_LINE < PROVISION_LINE && PROVISION_LINE < POST_CREATE_LINE && POST_CREATE_LINE < OUTCOME_LINE)); then
    fail "Dev Container provisioning ownership markers are out of order"
fi
if grep -Fq 'Mason receipt observation' "$FIRST_LOG"; then
    fail "Observation ran before devcontainer up completed"
fi
FIRST_RESULT="$(extract_result "$FIRST_LOG")"
FIRST_CONTAINER_ID="$(printf '%s' "$FIRST_RESULT" | jq -er '.containerId')"
[[ "$(printf '%s' "$FIRST_RESULT" | jq -r '.remoteUser')" == "vscode" ]] || fail "CLI did not select remoteUser vscode"
[[ "$(printf '%s' "$FIRST_RESULT" | jq -r '.remoteWorkspaceFolder')" == "/workspaces/dotfiles-lifecycle" ]] || fail "CLI selected the wrong workspace"

INSPECT="$(docker inspect "$FIRST_CONTAINER_ID")"
[[ "$(printf '%s' "$INSPECT" | jq -r '.[0].Config.User')" == "vscode" ]] || fail "Docker did not start as vscode"
if printf '%s' "$INSPECT" | jq -e '.[0].Config.Env | any(test("^(SSH_AUTH_SOCK|OP_SSH_AUTH_SOCK|GH_TOKEN|GITHUB_TOKEN)="))' >/dev/null; then
    fail "A host credential environment variable was persisted in the container"
fi
if printf '%s' "$INSPECT" | jq -e '.[0].Mounts | any((.Source + " " + .Destination) | test("(1[Pp]assword|proton-pass-ssh-agent|/\\.ssh(/|$)|ssh-auth)"))' >/dev/null; then
    fail "A host credential path was mounted in the container"
fi

run_devcontainer exec --workspace-folder "$WORKSPACE" \
    bash "/workspaces/dotfiles-lifecycle/tests/devcontainer/lifecycle_smoke.sh" \
    --inside "/workspaces/dotfiles-lifecycle" first

run_devcontainer up --workspace-folder "$WORKSPACE" 2>&1 | tee "$SECOND_LOG"
SECOND_RESULT="$(extract_result "$SECOND_LOG")"
SECOND_CONTAINER_ID="$(printf '%s' "$SECOND_RESULT" | jq -er '.containerId')"
[[ "$SECOND_CONTAINER_ID" == "$FIRST_CONTAINER_ID" ]] || fail "Second up replaced the existing container"

run_devcontainer exec --workspace-folder "$WORKSPACE" \
    bash "/workspaces/dotfiles-lifecycle/tests/devcontainer/lifecycle_smoke.sh" \
    --inside "/workspaces/dotfiles-lifecycle" second

cmp "$WORKSPACE/home/dot_config/nvim/lazy-lock.json" "$LOCK_SNAPSHOT"
printf 'Dev Container lifecycle and idempotence tests passed\n'
