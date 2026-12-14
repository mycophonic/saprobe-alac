# DO NOT EDIT MANUALLY.
# This file provides shared tasks common to all projects and managed by limen.
# Project recipes live in the root .justfile, below the shared-baseline import.

set working-directory := '../..'

# Silence just's per-line command echo; recipes announce themselves via _banner.
set quiet

# Shared private _banner recipe (see lib.just).
import 'lib.just'

default: code mod

# Only the linter fixes that cannot change what the program does: blank lines
# (wsl_v5), a comment's final period (godot), struct-tag alignment and order
# (tagalign, which tag lookup ignores), and the //nolint directives themselves
# (nolintlint, judging only the linters this pass runs). Every other fixer is
# a pattern rewrite whose author does not promise to preserve meaning, and
# several did not: intrange shortened a `<=` loop by one iteration, gocritic's
# preferFilepathJoin dropped a separator a path needed, usestdlibvars spelled
# labels as stdlib constants. Their findings stay findings, fixed by a person.
# golangci-lint has no per-linter fix switch, so the pass enables only these.
go_fixers := "wsl_v5,godot,tagalign,nolintlint"

# The admitted linter fixes, once per supported platform (see _per-platform in
# lib.just; a fixer only sees a platform's files on that platform's leg), then
# the formatters. The fixers apply what they can and exit 0 on what they
# cannot (--issues-exit-code 0): a finding left over is lint's to report, and
# a fixer that stopped the recipe on one would keep the formatters from ever
# running on a tree with a backlog. The formatters run LAST and to
# CONVERGENCE: `golangci-lint fmt` applies every formatter in one pass and the
# set is not confluent (one formatter's output can be another's work), so a
# single pass can leave a tree `fmt --diff` still rejects — `just fix` green,
# `just lint` red. Bounded, because two formatters undoing each other never
# settle: loop for the benign case, fail loudly for the other. Then the tree
# is proven to still compile, tests included: `go vet` type-checks _test.go
# where `go build` does not, run with the two analyzers `just do lint go vet`
# runs and no other, since `go vet` honours neither the rendered lint
# configuration nor `//nolint` and a fix must not fail on a finding lint
# never reports (book/linting-go.md).
code: (_banner "fix go" "go") (_go-tool "golangci-lint" "github.com/golangci/golangci-lint/v2/cmd/golangci-lint") _golangci-config _go-work (_per-platform go_modules_init + '; for module in "${modules[@]}"; do (cd -P "$module" && GOWORK=' + go_work + ' "$LIMEN_BUILD/tools/golangci-lint" run --fix --issues-exit-code 0 --enable-only ' + go_fixers + ' -c ' + golangci_config + ' ./...); done')
    #!/usr/bin/env bash
    set -euo pipefail
    # Every module the lint lane enters (go_modules_init in lib.just), each on its
    # own rendered configuration, as `lint go` checks it.
    modules=(.); for d in cmd/*/ internal/*/; do [ -f "${d}go.mod" ] || continue; modules+=("${d%/}"); done
    for module in "${modules[@]}"; do
        config={{ golangci_config }}
        max=5
        pass=0
        # Check first: an already-formatted tree costs one --diff and no rewrite.
        while ! (cd -P "$module" && "$LIMEN_BUILD/tools/golangci-lint" fmt --diff -c "$config" >/dev/null 2>&1); do
            pass=$((pass + 1))
            if [ "${pass}" -gt "${max}" ]; then
                echo "formatters did not converge after ${max} passes in ${module} — they are fighting each other." >&2
                echo "The residual diff below reverses on the next pass; fix the formatter config." >&2
                (cd -P "$module" && "$LIMEN_BUILD/tools/golangci-lint" fmt --diff -c "$config" >&2) || true
                exit 1
            fi
            (cd -P "$module" && "$LIMEN_BUILD/tools/golangci-lint" fmt -c "$config")
        done
        if ! GOWORK={{ go_work }} go -C "$module" vet -asmdecl -buildtag ./...; then
            echo "the fixers left ${module} not compiling: repair what they broke above, then run again." >&2
            exit 1
        fi
    done

# Tidy go.mod/go.sum, for every module (go_modules_init in lib.just), for
# .limen/tools/ (the analyzers' module) and for each isolated tool module
# (.limen/tools/<name>/go.mod, see _go-tool). A test module gets the files
# go_tidy_test_module computes: tidy with its parent from this tree, the
# parent named nowhere in them.
mod: (_banner "fix go" "mod")
    #!/usr/bin/env bash
    set -euo pipefail
    {{ go_tidy_test_module }}
    modules=(.); for d in cmd/*/ internal/*/; do [ -f "${d}go.mod" ] || continue; modules+=("${d%/}"); done
    for module in "${modules[@]}"; do
        case "$module" in
            internal/*)
                tidy_test_module "$module"
                tidy="$LIMEN_BUILD/work/${module##*/}/tidy"
                cmp -s "$tidy/go.mod" "$module/go.mod" || cp "$tidy/go.mod" "$module/go.mod"
                # No go.sum is written for a module that needs none.
                if [ -s "$tidy/go.sum" ] || [ -f "$module/go.sum" ]; then
                    cmp -s "$tidy/go.sum" "$module/go.sum" || cp "$tidy/go.sum" "$module/go.sum"
                fi
                ;;
            *)
                go -C "$module" mod tidy
                ;;
        esac
    done
    go -C .limen/tools mod tidy
    for m in .limen/tools/*/go.mod; do
        [ -f "$m" ] || continue
        go -C "${m%/go.mod}" mod tidy
    done

# Update every dependency to its latest version, then tidy.
up: (_banner "fix go" "up") && mod
    go get -u ./...
