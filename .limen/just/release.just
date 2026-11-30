# DO NOT EDIT MANUALLY.
# This file provides shared tasks common to all projects and managed by limen.
# Project recipes live in the root .justfile, below the shared-baseline import.

# Imported flat into the canonical .justfile — not a module — so the recipe can
# take arguments (`just do release v1.2.3`; a module invocation would parse the
# tag as a recipe path). Deliberately no settings and no _lib import here: an
# import's settings would apply to the whole importing module.

# Lanes: `vX.Y.Z` cuts the signed tag and pushes (CI builds, signs keyless,
# publishes; without a .release-go.yaml, the recipe creates the release page
# itself); `--local --dry-run` is an unsigned snapshot; `--ci` is the
# workflow half. usage() below and book/releasing.md have the details. There
# is no key-based lane: a release is signed keyless in CI or not at all
# (book/releasing.md, "The signing and provenance policy").
#
# Tag pushes are exactly one tag, never --tags. A signed tag already on HEAD is
# reused, so a failed publish retries safely.
# The arguments arrive as the script's own "$@" (positional-arguments), never
# interpolated into its text: a `{{ args }}` would run a `;` in an argument as
# a command before the tag below is validated.
[doc('Release: `vX.Y.Z` signed tag (+ CI artifacts when .release-go.yaml exists) · `--local --dry-run` · `--ci`')]
[positional-arguments]
release *args:
    #!/usr/bin/env bash
    set -euo pipefail
    # Artifacts are opt-in by carrying a goreleaser config. Without one the
    # default lane still releases: the signed tag IS the release (a Go module, a
    # tap, a configuration). --local --dry-run and --ci run goreleaser, so they require it.
    has_goreleaser() { [ -f .release-go.yaml ]; }
    require_goreleaser() {
        if ! has_goreleaser; then
            echo "this project has no .release-go.yaml — this lane runs goreleaser (see book/recipes.md); a tag-only release is 'just do release vX.Y.Z'." >&2
            exit 1
        fi
    }
    usage() {
        echo "usage: just do release <tag>                                               # signed tag + push; CI builds, signs (keyless), publishes (no .release-go.yaml: the release page, with notes)" >&2
        echo "       just do release --local --dry-run                                   # local unsigned snapshot into .build/release/" >&2
        echo "       just do release --ci                                                # workflow half of the default lane (GitHub Actions only)" >&2
    }
    require_clean() {
        # A dirty tree is the most common failure and goreleaser hard-refuses
        # it — check long before anything is created or pushed.
        if [ -n "$(git status --porcelain)" ]; then
            echo "the working tree is dirty — commit or stash before releasing:" >&2
            git status --short >&2
            exit 1
        fi
    }
    # A fourth segment is a fork's rebuild of the same upstream version
    # (v10.6.1.2, book/forks.md): never a -suffix, which semver sorts before
    # the release it rebuilds. A rebuild carries no prerelease of its own:
    # goreleaser reads no semver from it (--ci below), so a suffix would be
    # published as a full release.
    rebuild_tag_re='^v[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'
    require_version_tag() {
        if ! printf '%s' "$1" | grep -qE '^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z][0-9A-Za-z.-]*)?$' &&
            ! printf '%s' "$1" | grep -qE "$rebuild_tag_re"; then
            echo "'$1' is not a version tag (vX.Y.Z, vX.Y.Z-prerelease, or a fork's rebuild vX.Y.Z.N)." >&2
            exit 2
        fi
    }
    ensure_signed_tag() {
        # Create the signed tag — unless it already exists pointing at HEAD, so
        # a retry after a failed publish resumes instead of failing here.
        if existing=$(git rev-parse -q --verify "refs/tags/$1^{commit}"); then
            if [ "$existing" != "$(git rev-parse HEAD)" ]; then
                echo "tag $1 already exists and does not point at HEAD — refusing." >&2
                exit 1
            fi
            # Only reuse a pre-existing tag if it is itself SIGNED — otherwise a
            # lightweight or unsigned tag placed on HEAD by hand would be pushed,
            # silently bypassing the `git tag -s` guarantee. We check that a
            # signature block is PRESENT (a lightweight tag has no tag object;
            # `git cat-file tag` on it fails and greps empty) rather than running
            # `git verify-tag`: verification additionally needs the signer's key
            # to be trusted — the GPG keyring, or gpg.ssh.allowedSignersFile for
            # SSH — and would reject a legitimately SSH-signed tag when that is
            # not set up, breaking the very retry this branch exists for.
            # Read first, searched after: piped into grep -q, which closes the
            # pipe at its match, git is killed by SIGPIPE under pipefail and a
            # signed tag reads as unsigned.
            object="$(git cat-file tag "refs/tags/$1" 2>/dev/null || true)"
            if ! printf '%s\n' "$object" | grep -qE '^-----BEGIN [A-Z0-9]+ SIGNATURE-----'; then
                echo "tag $1 is on HEAD but is not a signed tag — refusing to reuse it." >&2
                echo "delete it and let the release create a fresh signed tag: git tag -d $1" >&2
                exit 1
            fi
            echo "tag $1 already on HEAD (signed) — reusing it."
        else
            git tag -s "$1" -m "$1"
        fi
    }
    # CI lane: pushing the v* tag is what starts the release workflow — the one
    # publisher in this lane.
    # No tag while a pull request is open, a bot's included: what is open is
    # part of the release or the next one's first commit, and both say wait
    # (book/recipes.md). A pull request the human parks, one the release must
    # not carry and that is not closed only to tag, is named in PARKED_PRS
    # (numbers, space-separated); it is printed as skipped, and every other
    # open one still blocks. gh resolves the repository from origin, the
    # remote the tag goes to.
    require_empty_queue() {
        local repo list number title blocking=0
        repo=$(git remote get-url origin)
        # The list first, so a gh failure refuses: fed through a process
        # substitution the loop would read nothing and the tag would proceed
        # against an unknown queue.
        list=$(gh pr list --state open --json number,title --jq '.[] | "\(.number)\t\(.title)"' -R "$repo") || {
            echo "gh pr list failed: the queue is unknown, no tag." >&2
            exit 1
        }
        while IFS=$'\t' read -r number title; do
            [ -n "$number" ] || continue
            case " ${PARKED_PRS:-} " in
                *" $number "*) echo "parked, not blocking the tag (PARKED_PRS): #$number $title" ;;
                *) echo "open, blocking the tag: #$number $title" >&2; blocking=1 ;;
            esac
        done <<< "$list"
        if [ "$blocking" = 1 ]; then
            echo "a release waits for an empty queue: merge or close what is open, or name a parked pull request in PARKED_PRS." >&2
            exit 1
        fi
    }
    tag_and_push() {
        ensure_signed_tag "$1"
        git push origin HEAD
        git push origin "refs/tags/$1"
    }
    case "${1:-}" in
        --local)
            shift
            require_goreleaser
            if [ "${1:-}" = "--dry-run" ]; then
                # Snapshot builds skip signing: no key material needed. The
                # SBOMs are still made, so a dry run proves the whole lane.
                exec goreleaser release --config .release-go.yaml --snapshot --clean --skip=sign
            fi
            usage
            exit 2
            ;;
        --ci)
            # The workflow half: the tag exists (its push triggered this run,
            # and CI checks out exactly that commit), publishing uses the
            # workflow's GITHUB_TOKEN, and signing is keyless — the OIDC
            # identity replaces any key.
            require_goreleaser
            if [ -z "${GITHUB_ACTIONS:-}" ]; then
                echo "--ci is the workflow half — locally, 'just do release <tag>' cuts the tag CI releases." >&2
                exit 1
            fi
            # It publishes, and the push of a tag is the one event that does:
            # a run someone starts by hand is a dry run whatever ref it is
            # started on, a tag included, and a workflow that forgot to say so
            # is stopped here. A reusable lane reads its caller's event.
            if [ "${GITHUB_EVENT_NAME:-}" != push ] || [ "${GITHUB_REF_TYPE:-}" != tag ]; then
                echo "--ci publishes, and only the push of a tag does: this run is '${GITHUB_EVENT_NAME:-}' on ${GITHUB_REF_TYPE:-no ref} '${GITHUB_REF_NAME:-}'." >&2
                exit 1
            fi
            if [ -z "${ACTIONS_ID_TOKEN_REQUEST_URL:-}" ]; then
                echo "no OIDC token available — the workflow needs 'id-token: write' for keyless signing." >&2
                exit 1
            fi
            if [ -z "${GITHUB_TOKEN:-}" ]; then
                echo "GITHUB_TOKEN is not set — pass the workflow token to this step's env." >&2
                exit 1
            fi
            if ! git describe --exact-match --tags HEAD >/dev/null 2>&1; then
                echo "HEAD carries no tag — this lane only runs on a tag push." >&2
                exit 1
            fi
            # goreleaser refuses a tag that is not semver, and a fork's
            # rebuild tag is not: --skip=validate is its one way past, and it
            # also drops goreleaser's dirty-tree and tag-at-HEAD checks, so
            # the two are made here first, on the tag this run was pushed for.
            opts=()
            tag="${GITHUB_REF_NAME:-}"
            if printf '%s' "$tag" | grep -qE "$rebuild_tag_re"; then
                require_clean
                if ! git describe --exact-match --tags --match "$tag" HEAD >/dev/null 2>&1; then
                    echo "$tag is not on HEAD — this lane releases the tag its run was pushed for." >&2
                    exit 1
                fi
                export GORELEASER_CURRENT_TAG="$tag"
                opts+=(--skip=validate)
            fi
            exec goreleaser release --config .release-go.yaml --clean ${opts[@]+"${opts[@]}"}
            ;;
        --dry-run)
            echo "dry runs are a local concern: use 'just do release --local --dry-run'." >&2
            exit 2
            ;;
        "")
            usage
            exit 2
            ;;
        -*)
            echo "unknown option: $1" >&2
            usage
            exit 2
            ;;
        *)
            # The default lane: cut the signed tag and push — the release
            # workflow takes it from here.
            tag="$1"
            shift
            if [ $# -gt 0 ]; then
                echo "unexpected argument: $1" >&2
                usage
                exit 2
            fi
            require_version_tag "$tag"
            require_clean
            require_empty_queue
            tag_and_push "$tag"
            if has_goreleaser; then
                echo "tag $tag pushed — the release workflow builds, signs, and publishes from here."
            else
                # No artifacts to build, but every tag has a release page,
                # with GitHub's notes from the merged pull requests (grouped
                # by .github/release.yml): the laptop makes it, through the
                # pinned gh and the human's own auth, on the repository the
                # tag went to (gh would otherwise pick between origin and
                # upstream by its own rules). --verify-tag refuses a tag that
                # has not reached origin. GitHub starts the notes at the last
                # PUBLISHED release, so a repository whose earlier tags had no
                # page gets every pull request since inception unless the
                # previous tag is named. A retry finds the page and leaves it.
                repo="$(git remote get-url origin)"
                if gh release view "$tag" -R "$repo" >/dev/null 2>&1; then
                    echo "tag $tag pushed — its release page already exists (a retry): nothing to build or publish."
                else
                    opts=(--verify-tag --generate-notes)
                    # The previous tag must exist on the remote: a tag deleted
                    # there survives in a clone (pull prunes no tags), and gh
                    # answers HTTP 400 to a start tag GitHub does not know.
                    if previous="$(git describe --tags --match "v*" --abbrev=0 "$tag^" 2>/dev/null)"; then
                        if git ls-remote --exit-code --tags origin "refs/tags/$previous" >/dev/null 2>&1; then
                            opts+=(--notes-start-tag "$previous")
                        else
                            echo "previous tag $previous is not on origin (deleted there, kept here): the notes start at GitHub's last published release." >&2
                        fi
                    fi
                    case "$tag" in *-*) opts+=(--prerelease) ;; esac
                    gh release create "$tag" -R "$repo" "${opts[@]}"
                    echo "tag $tag pushed and its release page created — no .release-go.yaml, so nothing else to build or publish."
                fi
            fi
            ;;
    esac

# goreleaser's sign command (.release-go.yaml `signs:`): one keyless
# signature over a release file, in CI. cosign gives up on Fulcio at the first
# dropped connection and retries Rekor once, so a reset on the runner fails
# the release with nothing wrong in it. Every attempt is a fresh key, a fresh
# certificate and a new log entry, so one that failed halfway cannot collide
# with the next; its partial bundle is removed first.
[doc("Sign a release file keyless with cosign into a Sigstore bundle (goreleaser's sign command)")]
[positional-arguments]
release-sign file bundle:
    #!/usr/bin/env bash
    set -euo pipefail
    file="$1" bundle="$2"
    for attempt in 1 2 3; do
        rm -f "$bundle"
        if cosign sign-blob --yes --bundle "$bundle" "$file" && [ -s "$bundle" ]; then
            exit 0
        fi
        [ "$attempt" -lt 3 ] || { echo "release-sign: $file could not be signed" >&2; exit 1; }
        sleep $((attempt * 15))
    done

# The matrix lane's plan (limen-release-matrix.yaml, book/releasing.md): a
# project whose release is built on several runners says which in its own
# `release-plan` recipe, and this holds what that prints to the shape the lane
# reads, then prints it back on one line. A leg is a name the project's
# recipes are handed back and a runner; the name also names the leg's assets
# between jobs, hence its alphabet. A runner is one image at a version, as
# every canonical workflow names its own: `-latest` moves under a release,
# at the end of a label (ubuntu-latest) or inside it (macos-latest-xlarge).
[doc("The legs of a release built on several runners: the project's `release-plan`, held to the lane's shape")]
[positional-arguments]
release-legs *args:
    #!/usr/bin/env bash
    set -euo pipefail
    printed="$(just release-plan "$@")"
    refuse() {
        echo "release-plan: $1" >&2
        echo 'the shape is {"build": [{"leg": "<name>", "runner": "<image>"}, ...], "smoke": [...]}; it printed:' >&2
        printf '%s\n' "$printed" >&2
        exit 1
    }
    # One document, and that one judged: handed several, jq judges each and
    # answers for the last, so a plan printed ahead of another would pass
    # unread.
    plan="$(printf '%s\n' "$printed" |
        jq --binary --slurp --compact-output 'if length == 1 then .[0] else error("not one document") end' 2> /dev/null)" ||
        refuse "what it prints is not one JSON document"
    holds() { printf '%s\n' "$plan" | jq --exit-status "$@" > /dev/null 2>&1; }
    # One list of the plan, held to a filter; its name reaches jq as data.
    within() { printf '%s\n' "$plan" | list="$1" jq '.[env.list]' | jq --exit-status "$2" > /dev/null 2>&1; }
    holds 'type == "object" and (keys | sort) == ["build", "smoke"]' ||
        refuse 'it prints one object with two keys, "build" and "smoke"'
    # The names are held from their first character to their last, \A to \z:
    # `$` would take a name that ends in a newline.
    for list in build smoke; do
        within "$list" 'type == "array" and
            all(.[]; type == "object" and (keys | sort) == ["leg", "runner"] and
                (.leg | type) == "string" and (.runner | type) == "string")' ||
            refuse "\"$list\" is a list of legs, each a \"leg\" and a \"runner\" and nothing else"
        within "$list" 'all(.[]; .leg | test("\\A[a-z0-9][a-z0-9._-]{0,63}\\z"))' ||
            refuse "a leg of \"$list\" is not a name of at most 64 of a-z, 0-9, '.', '_' and '-', the first a letter or a digit"
        within "$list" 'all(.[]; .runner | test("\\A[a-z0-9][a-z0-9._-]*\\z") and (test("-latest(-|\\z)") | not))' ||
            refuse "a runner of \"$list\" is not one image at a version (ubuntu-24.04; never -latest, which moves under a release)"
        within "$list" '(map(.leg) | unique | length) == length' ||
            refuse "two legs of \"$list\" carry the same name"
    done
    holds '.build | length > 0' || refuse 'a release builds on at least one leg: "build" is empty'
    printf '%s\n' "$plan" | jq --binary --compact-output '{build, smoke}'

# The matrix lane's gathering: every build leg's assets, one directory a leg
# under the leg's name, moved under .build/assets/, where .release-go.yaml and
# the project's recipes read them. A name two legs wrote is refused, since
# one would silently replace the other, and so are two names that differ by
# case alone, which are one file on the volume of a macOS or a Windows leg.
# Anything but a regular file is refused, a leg writing its assets flat, and
# so is a hidden one, so that nothing a leg wrote is left behind unsaid.
[doc("Gather the legs' assets (one directory a leg) under .build/assets/, refusing a name two legs wrote")]
[positional-arguments]
release-gather from:
    #!/usr/bin/env bash
    set -euo pipefail
    from="$1"
    refuse() { echo "release-gather: $1" >&2; exit 1; }
    [ -d "$from" ] || refuse "$from is not a directory"
    mkdir -p .build/assets
    shopt -s nullglob dotglob
    already=(.build/assets/*)
    [ "${#already[@]}" -eq 0 ] ||
        refuse ".build/assets/ is not empty: the assets gathered are the legs' and nothing else"
    # Who wrote what, a line an asset: the leg, a tab, the name in lower
    # case. The name reaches awk through its environment, which reads it as
    # it is: handed as a variable, a backslash in it would be an escape.
    owners="$(mktemp "${TMPDIR:-/tmp}/release-gather.XXXXXX")"
    trap 'rm -f "$owners"' EXIT
    legs=0
    for dir in "$from"/*; do
        leg="${dir##*/}"
        [ -d "$dir" ] && [ ! -L "$dir" ] ||
            refuse "$leg is not a leg's directory: $from holds one directory a leg"
        legs=$((legs + 1))
        files=0
        for file in "$dir"/*; do
            name="${file##*/}"
            [ -f "$file" ] && [ ! -L "$file" ] ||
                refuse "$leg wrote $name, which is not a regular file: a leg writes its assets flat under .build/assets/"
            case "$name" in
                .*) refuse "$leg wrote $name, a hidden file: an asset has a name that shows" ;;
            esac
            folded="$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')"
            other="$(folded="$folded" awk 'substr($0, index($0, "\t") + 1) == ENVIRON["folded"] { print substr($0, 1, index($0, "\t") - 1) }' "$owners")"
            [ -z "$other" ] ||
                refuse "$name is written by two legs, $other and $leg, or differs from the other's by case alone: one would replace the other"
            # A string's comparison above, never a number's: awk compares two
            # fields that look like numbers as numbers, and 1.0 and 1.00 are
            # two assets. The volume's own word last, for whatever it folds
            # beyond case.
            [ ! -e ".build/assets/$name" ] && [ ! -L ".build/assets/$name" ] ||
                refuse "$name, of $leg, is a name this volume already holds among the assets: one would replace the other"
            printf '%s\t%s\n' "$leg" "$folded" >> "$owners"
            mv "$file" ".build/assets/$name"
            files=$((files + 1))
        done
        [ "$files" -gt 0 ] || refuse "$leg wrote no asset"
    done
    [ "$legs" -gt 0 ] || refuse "$from holds no leg's assets"
    echo "gathered under .build/assets/:"
    ls -1 .build/assets
