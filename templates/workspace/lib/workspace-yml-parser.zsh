#!/usr/bin/env zsh
# workspace-yml-parser.zsh — load + query + validate workspace.yml.
# Public API: wsyml::load, wsyml::get, wsyml::validate, wsyml::packages, wsyml::package_field, wsyml::groups, wsyml::remotes, wsyml::toolkit, wsyml::tasks_layout, wsyml::tasks_name

source "${${(%):-%x}:A:h}/workspace-archetypes.zsh"

typeset -gA _WSYML_STATE

# wsyml::get takes yq expressions and prints what `yq -o=tsv` prints, but a yq process costs about
# twice a jq one, and a regen makes hundreds of calls. So where jq is on PATH it evaluates them,
# with yq's two words it lacks — `keys` in document order, and `tag` — and yq's tsv output: a
# scalar raw, an array of scalars on one line joined by tabs, a map or any other array no value.
# A number keeps its spelling in jq 1.7, so `1.0` prints as written and tags as a float.
typeset -g _WSYML_JQ_PRELUDE='def keys: keys_unsorted;
def tag: if type == "object" then "!!map" elif type == "array" then "!!seq"
  elif type == "string" then "!!str" elif type == "boolean" then "!!bool"
  elif type == "null" then "!!null" elif (tostring | test("[.eE]")) then "!!float" else "!!int" end;
def _wsyml_tsv: if type == "object" then error("map")
  elif type == "array" then
    if length == 0 then empty
    elif all(.[]; type != "object" and type != "array") then map(tostring) | join("\t")
    else error("array") end
  else tostring end;'

# The tokens of the tests axis. What each one means is the table in
# skills/test-frameworks/SKILL.md; a guard keeps the two lists equal, so a value added to the axis
# cannot land here and be missed in the templates, or the other way round.
typeset -ga WSYML_TESTS_KINDS=(swift-testing xctest quick-nimble)

wsyml::load() {
  # NOTE: do not name this local `path` — in zsh `path` is tied to `PATH`,
  # so `local path=...` clobbers the array used for command lookup and
  # breaks every subsequent `command -v` / external invocation.
  local _path="$1"
  if [[ -z "$_path" ]]; then
    print -u2 "wsyml::load: missing path argument"
    return 4
  fi
  if [[ ! -r "$_path" ]]; then
    print -u2 "wsyml::load: cannot read $_path"
    return 4
  fi
  if ! command -v yq >/dev/null 2>&1; then
    print -u2 "wsyml::load: yq not on PATH (install: brew install yq)"
    return 3
  fi
  local json
  if ! json="$(yq -o=json eval '.' "$_path" 2>&1)"; then
    print -u2 "wsyml::load: yq parse failed: $json"
    return 2
  fi
  _WSYML_STATE[json]="$json"
  _WSYML_STATE[path]="$_path"
  # jq from 1.7 only, the version regen already asks of it: below that, or with no jq, yq. The
  # version is cut at its first non-digit, non-dot character, as regen cuts it (jq-1.7.1-apple,
  # jq-1.6rc2). WSYML_ENGINE=yq keeps the yq path reachable where jq is installed, for the test
  # that holds the two equal.
  local jqv
  _WSYML_STATE[engine]=yq
  if [[ "${WSYML_ENGINE:-}" != yq ]] && jqv="$(jq --version 2>/dev/null)"; then
    jqv="${${jqv#jq-}%%[^0-9.]*}"
    autoload -Uz is-at-least
    [[ -n "$jqv" ]] && is-at-least 1.7 "$jqv" && _WSYML_STATE[engine]=jq
  fi
  return 0
}

wsyml::get() {
  local expr="$1"
  if [[ -z "${_WSYML_STATE[json]:-}" ]]; then
    print -u2 "wsyml::get: no document loaded; call wsyml::load first"
    return 4
  fi
  local val
  if [[ "${_WSYML_STATE[engine]:-}" == jq ]]; then
    val="$(print -r -- "${_WSYML_STATE[json]}" | jq -r "$_WSYML_JQ_PRELUDE ($expr) | _wsyml_tsv" 2>/dev/null)"
  else
    val="$(print -r -- "${_WSYML_STATE[json]}" | yq -p=json -o=tsv eval "$expr" - 2>/dev/null)"
  fi
  if [[ -z "$val" || "$val" == "null" ]]; then
    return 1
  fi
  print -r -- "$val"
  return 0
}

wsyml::packages() {
  wsyml::get '.packages[].name'
}

wsyml::groups() {
  wsyml::get '.package_groups[].name'
}

wsyml::remotes() {
  wsyml::get '.remotes[]'
}

wsyml::package_field() {
  local name="$1" key="$2"
  if [[ -z "$name" || -z "$key" ]]; then
    print -u2 "wsyml::package_field: usage: <package-name> <field-key>"
    return 4
  fi
  wsyml::get ".packages[] | select(.name == \"$name\") | .$key"
}

# The toolkit answers spine-toolkit:setup receives; an absent key is its default.
wsyml::toolkit() {
  local key="$1" def val
  case "$key" in
    lang)     def=en ;;
    mode)     def=manual ;;
    progress) def=normal ;;
    *)
      print -u2 "wsyml::toolkit: unknown key '$key' (lang|mode|progress)"
      return 4
      ;;
  esac
  if [[ -z "${_WSYML_STATE[json]:-}" ]]; then
    print -u2 "wsyml::toolkit: no document loaded; call wsyml::load first"
    return 4
  fi
  val="$(wsyml::get ".toolkit.$key" 2>/dev/null)" || val="$def"
  print -r -- "$val"
}

# The task-root layout the tasks block names. Work iff tasks.enabled is not false, mode is sibling
# or symlink, and the last segment of path is Work; anything else is the old layout. Defaults:
# mode sibling, path ./Tasks. A missing path in symlink mode is ./Tasks, which stays legal.
wsyml::_tasks_last_segment() {
  local p
  p="$(wsyml::get '.workspace.tasks.path' 2>/dev/null)" || p='./Tasks'
  while [[ "$p" == */ && "$p" != / ]]; do p="${p%/}"; done
  print -r -- "${p:t}"
}

wsyml::tasks_layout() {
  if [[ -z "${_WSYML_STATE[json]:-}" ]]; then
    print -u2 "wsyml::tasks_layout: no document loaded; call wsyml::load first"
    return 4
  fi
  local enabled mode last
  enabled="$(wsyml::get '.workspace.tasks.enabled' 2>/dev/null)" || enabled=true
  mode="$(wsyml::get '.workspace.tasks.mode' 2>/dev/null)" || mode=sibling
  last="$(wsyml::_tasks_last_segment)"
  if [[ "$enabled" != false && ( "$mode" == sibling || "$mode" == symlink ) && "$last" == Work ]]; then
    print -r -- work
  else
    print -r -- legacy
  fi
}

# The folder name of the task root: Work or Tasks for sibling and symlink, the basename of path in
# path mode. It does not look at tasks.enabled; callers check that themselves.
wsyml::tasks_name() {
  if [[ -z "${_WSYML_STATE[json]:-}" ]]; then
    print -u2 "wsyml::tasks_name: no document loaded; call wsyml::load first"
    return 4
  fi
  local mode
  mode="$(wsyml::get '.workspace.tasks.mode' 2>/dev/null)" || mode=sibling
  if [[ "$mode" == path ]]; then
    print -r -- "$(wsyml::_tasks_last_segment)"
  elif [[ "$(wsyml::tasks_layout)" == work ]]; then
    print -r -- Work
  else
    print -r -- Tasks
  fi
}

wsyml::validate() {
  if [[ -z "${_WSYML_STATE[json]:-}" ]]; then
    print -u2 "wsyml::validate: no document loaded"
    return 4
  fi
  # Hoist all per-iteration locals to the top so subsequent loop assignments
  # don't re-declare. In zsh, a bare `local NAME` (no RHS) for a name that's
  # already declared in the same function prints `name=value` to stdout.
  local errs=0
  local _path="${_WSYML_STATE[path]}"
  local ws_name pkg_count app_count pkgs upkgs groups remote_list
  local known_archs="api-contract engine library feature"
  local p g d r k pg deps git_keys arch ver allowed a rule dep_arch
  local tasks_path tasks_enabled tasks_mode tasks_symlink_target tasks_last author
  local docs_path docs_enabled docs_mode docs_symlink_target
  local toolkit_lang toolkit_mode toolkit_progress
  local has_project proj_name app_keys ak app_repo
  local v mp_keys mpk mpv
  local plat_keys pk pv tests_kind plat_declared plat_tag
  local ext_n j ext_tag ext_url ver_tag ver_key ver_val vkeys nvkeys
  local -a vkeys_arr
  local -A seen dups group_set remote_set allowed_set seen_repos

  # Rule 1: workspace.name required, matches [A-Za-z][A-Za-z0-9-]*
  ws_name="$(wsyml::get '.workspace.name' || true)"
  if [[ -z "$ws_name" ]]; then
    print -u2 "$_path: workspace.name is required"
    ((errs++))
  elif [[ ! "$ws_name" =~ ^[A-Za-z][A-Za-z0-9-]*$ ]]; then
    print -u2 "$_path: workspace.name '$ws_name' must match [A-Za-z][A-Za-z0-9-]*"
    ((errs++))
  fi

  # Rule 2: packages required, >= 1 — unless project.apps declares an app, which needs no package.
  pkg_count="$(wsyml::get '.packages | length' || echo 0)"
  app_count="$(wsyml::get '.project.apps | length' 2>/dev/null || echo 0)"
  if (( pkg_count < 1 && app_count < 1 )); then
    print -u2 "$_path: packages must have at least 1 entry (or project.apps at least 1 app)"
    ((errs++))
  fi

  # Rule 3: package name uniqueness
  pkgs="$(wsyml::packages)"
  for p in ${(f)pkgs}; do
    if (( ${+seen[$p]} )); then
      (( ${+dups[$p]} )) || { print -u2 "$_path: duplicate package name '$p'"; ((errs++)); }
      dups[$p]=1
    fi
    seen[$p]=1
  done
  # A duplicate name selects every entry carrying it and would join their fields into one value,
  # so the per-package rules below check only the names rule 3 accepted.
  upkgs=""
  for p in ${(f)pkgs}; do (( ${+dups[$p]} )) || upkgs+="$p"$'\n'; done

  # Rule 4: package_groups reference check
  groups="$(wsyml::groups || true)"
  if [[ -n "$groups" ]]; then
    for g in ${(f)groups}; do group_set[$g]=1; done
    for p in ${(f)upkgs}; do
      pg="$(wsyml::package_field "$p" group || true)"
      if [[ -z "$pg" ]]; then
        print -u2 "$_path: package '$p' missing required group (package_groups present)"
        ((errs++))
      elif (( ! ${+group_set[$pg]} )); then
        print -u2 "$_path: package '$p' references unknown group '$pg'"
        ((errs++))
      fi
    done
  fi

  # Rule 5–8: per-package field checks
  remote_list="$(wsyml::remotes || true)"
  for r in ${(f)remote_list}; do remote_set[$r]=1; done

  for p in ${(f)upkgs}; do
    # Rule 5: deps reference
    deps="$(wsyml::package_field "$p" 'deps[]' 2>/dev/null || true)"
    for d in ${(f)deps}; do
      if (( ! ${+seen[$d]} )); then
        print -u2 "$_path: package '$p' depends on unknown package '$d'"
        ((errs++))
      fi
    done

    # Rule 6: git remotes subset. A package with no remote (`git: {}` or no `git`) is valid:
    # bootstrap.sh lists it with no url and skips it where it is missing. A declared url is non-empty.
    git_keys="$(wsyml::get ".packages[] | select(.name == \"$p\") | .git | keys | .[]" 2>/dev/null || true)"
    for k in ${(f)git_keys}; do
      if (( ! ${+remote_set[$k]} )); then
        print -u2 "$_path: package '$p' uses unknown remote '$k' (declare in top-level remotes[])"
        ((errs++))
      fi
      v="$(wsyml::get ".packages[] | select(.name == \"$p\") | .git.\"$k\"" 2>/dev/null || true)"
      if [[ -z "${v//[[:space:]]/}" ]]; then
        print -u2 "$_path: package '$p' has empty git URL for remote '$k'"
        ((errs++))
      fi
    done

    # Rule 7: archetype enum
    arch="$(wsyml::package_field "$p" archetype || true)"
    if [[ -z "$arch" || ! " $known_archs " == *" $arch "* ]]; then
      print -u2 "$_path: package '$p' invalid archetype '$arch' (allowed: $known_archs)"
      ((errs++))
    fi

    # Rule 8: semver M.m.p, no pre-release/build
    ver="$(wsyml::package_field "$p" version || true)"
    if [[ ! "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
      print -u2 "$_path: package '$p' invalid version '$ver' (expected M.m.p)"
      ((errs++))
    fi

    # Rule 10: a dep's archetype is one this package's archetype may depend on, unless allowed_deps
    # names the dep as an exception. An allowed_deps entry must itself be a package.
    allowed="$(wsyml::get ".packages[] | select(.name == \"$p\") | .allowed_deps[]?" 2>/dev/null || true)"
    allowed_set=()
    for a in ${(f)allowed}; do
      if (( ! ${+seen[$a]} )); then
        print -u2 "$_path: package '$p' allowed_deps entry '$a' is not a package"
        ((errs++))
      fi
      allowed_set[$a]=1
    done
    if [[ " $known_archs " == *" $arch "* ]]; then
      rule=" $(wsarch::default_allowed "$arch") "
      for d in ${(f)deps}; do
        (( ${+seen[$d]} )) || continue
        (( ${+dups[$d]} )) && continue
        (( ${+allowed_set[$d]} )) && continue
        dep_arch="$(wsyml::package_field "$d" archetype || true)"
        [[ "$rule" == *" $dep_arch "* ]] && continue
        print -u2 "$_path: package '$p' ($arch) may not depend on '$d' ($dep_arch); list '$d' in allowed_deps to allow it"
        ((errs++))
      done
    fi
  done

  # Rule 11: workspace.tasks schema.
  # - tasks.enabled must be boolean (default true).
  # - tasks.mode must be one of sibling|path|symlink (default sibling).
  # - tasks.path must be relative for sibling/path modes (default ./Tasks);
  #   absolute paths and `..` segments are rejected. In symlink mode it names the link
  #   in the root: ./Work for the Work layout; anything else keeps the old layout's link, Tasks.
  # - tasks.symlink_target is required (non-empty) for symlink mode; ignored otherwise.
  tasks_path="$(wsyml::get '.workspace.tasks.path' 2>/dev/null || echo './Tasks')"
  tasks_enabled="$(wsyml::get '.workspace.tasks.enabled' 2>/dev/null || echo 'true')"
  tasks_mode="$(wsyml::get '.workspace.tasks.mode' 2>/dev/null || echo 'sibling')"
  tasks_symlink_target="$(wsyml::get '.workspace.tasks.symlink_target' 2>/dev/null || echo '')"
  case "$tasks_enabled" in
    true|false) ;;
    *)
      print -u2 "$_path: tasks.enabled must be boolean (true|false); got '$tasks_enabled'"
      ((errs++))
      ;;
  esac
  case "$tasks_mode" in
    sibling|path|symlink) ;;
    *)
      print -u2 "$_path: tasks.mode must be one of sibling|path|symlink; got '$tasks_mode'"
      ((errs++))
      ;;
  esac
  if [[ "$tasks_mode" == "sibling" || "$tasks_mode" == "path" ]]; then
    if [[ "$tasks_path" = /* ]]; then
      print -u2 "$_path: tasks.path must be relative to the workspace root; got absolute '$tasks_path'"
      ((errs++))
    fi
    if [[ "$tasks_path" == *..* ]]; then
      print -u2 "$_path: tasks.path must not contain '..' segments; got '$tasks_path'"
      ((errs++))
    fi
  fi
  if [[ "$tasks_mode" == "symlink" && -z "$tasks_symlink_target" ]]; then
    print -u2 "$_path: tasks.mode=symlink requires non-empty tasks.symlink_target"
    ((errs++))
  fi
  # Rule 11 (layout): ./Work is the sibling layout; a symlink's path names the link.
  tasks_last="$(wsyml::_tasks_last_segment)"
  if [[ "$tasks_mode" == "path" && "$tasks_last" == "Work" ]]; then
    print -u2 "$_path: tasks.path ./Work is the sibling layout; use mode: sibling"
    ((errs++))
  fi
  if [[ "$tasks_mode" == "symlink" && "$tasks_last" != "Work" && "$tasks_last" != "Tasks" ]]; then
    print -u2 "$_path: tasks.path in symlink mode names the link: Work or Tasks; got '$tasks_path'"
    ((errs++))
  fi

  # Rule 11b: workspace.docs schema. Same rules as tasks (mirrored).
  docs_path="$(wsyml::get '.workspace.docs.path' 2>/dev/null || echo './Docs')"
  docs_enabled="$(wsyml::get '.workspace.docs.enabled' 2>/dev/null || echo 'true')"
  docs_mode="$(wsyml::get '.workspace.docs.mode' 2>/dev/null || echo 'sibling')"
  docs_symlink_target="$(wsyml::get '.workspace.docs.symlink_target' 2>/dev/null || echo '')"
  case "$docs_enabled" in
    true|false) ;;
    *)
      print -u2 "$_path: docs.enabled must be boolean (true|false); got '$docs_enabled'"
      ((errs++))
      ;;
  esac
  case "$docs_mode" in
    sibling|path|symlink) ;;
    *)
      print -u2 "$_path: docs.mode must be one of sibling|path|symlink; got '$docs_mode'"
      ((errs++))
      ;;
  esac
  if [[ "$docs_mode" == "sibling" || "$docs_mode" == "path" ]]; then
    if [[ "$docs_path" = /* ]]; then
      print -u2 "$_path: docs.path must be relative to the workspace root; got absolute '$docs_path'"
      ((errs++))
    fi
    if [[ "$docs_path" == *..* ]]; then
      print -u2 "$_path: docs.path must not contain '..' segments; got '$docs_path'"
      ((errs++))
    fi
  fi
  if [[ "$docs_mode" == "symlink" && -z "$docs_symlink_target" ]]; then
    print -u2 "$_path: docs.mode=symlink requires non-empty docs.symlink_target"
    ((errs++))
  fi

  # Rule 11c: toolkit answers. Every key is optional; wsyml::toolkit supplies the default.
  toolkit_lang="$(wsyml::toolkit lang)"
  toolkit_mode="$(wsyml::toolkit mode)"
  toolkit_progress="$(wsyml::toolkit progress)"
  case "$toolkit_lang" in
    en|ru) ;;
    *)
      print -u2 "$_path: toolkit.lang must be one of en|ru; got '$toolkit_lang'"
      ((errs++))
      ;;
  esac
  case "$toolkit_mode" in
    manual|auto) ;;
    *)
      print -u2 "$_path: toolkit.mode must be one of manual|auto; got '$toolkit_mode'"
      ((errs++))
      ;;
  esac
  case "$toolkit_progress" in
    quiet|normal|live) ;;
    *)
      print -u2 "$_path: toolkit.progress must be one of quiet|normal|live; got '$toolkit_progress'"
      ((errs++))
      ;;
  esac

  # Rule 14: bootstrap.git_author format (when supplied)
  author="$(wsyml::get '.bootstrap.git_author' 2>/dev/null || true)"
  if [[ -n "$author" && "$author" != "null" ]]; then
    if [[ ! "$author" =~ '^[^<]+<[^@]+@[^>]+>$' ]]; then
      print -u2 "$_path: bootstrap.git_author '$author' must match 'Name <email@host>'"
      ((errs++))
    fi
  fi

  # Rule 15: defaults.platforms and defaults.tests. Both optional — an absent block means the
  # toolkit's own floor (ios 17.0, macos 14.0) and swift-testing; see wspkg::platform_floor.
  # A non-map platforms (a scalar, or []) walks the key loop with nothing to iterate and would
  # otherwise pass silently, then feed wspkg::platform_floor a `has("platforms")` of true with no
  # keys to answer it — every generated manifest ends up with platforms: [] and no floor at all.
  # An empty map {} passes the type check but has no keys to iterate, so it also renders
  # platforms: [] in the generated manifest — reject it too.
  plat_declared="$(wsyml::get '.defaults | has("platforms")' 2>/dev/null || print -- false)"
  if [[ "$plat_declared" == true ]]; then
    plat_tag="$(wsyml::get '.defaults.platforms | tag' 2>/dev/null || true)"
    if [[ "$plat_tag" != '!!map' ]]; then
      print -u2 "$_path: defaults.platforms must be a map of ios/macos to a version"
      ((errs++))
    else
      plat_keys="$(wsyml::get '.defaults.platforms | keys | .[]?' 2>/dev/null || true)"
      if [[ -z "$plat_keys" ]]; then
        print -u2 "$_path: defaults.platforms must have at least one entry (ios|macos)"
        ((errs++))
      else
        for pk in ${(f)plat_keys}; do
          [[ -z "$pk" ]] && continue
          case "$pk" in
            ios|macos) ;;
            *)
              print -u2 "$_path: defaults.platforms.$pk rejected (ios|macos only)"
              ((errs++))
              continue
              ;;
          esac
          pv="$(wsyml::get ".defaults.platforms.$pk" 2>/dev/null || true)"
          if [[ ! "$pv" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
            print -u2 "$_path: defaults.platforms.$pk '$pv' must match semver M.m.p"
            ((errs++))
          fi
        done
      fi
    fi
  fi
  tests_kind="$(wsyml::get '.defaults.tests' 2>/dev/null || true)"
  # (Ie) compares literally; (r) would match the value as a glob and accept `tests: "*"`.
  if [[ -n "$tests_kind" ]] && (( ! ${WSYML_TESTS_KINDS[(Ie)$tests_kind]} )); then
    print -u2 "$_path: defaults.tests '$tests_kind' must be ${(j:|:)WSYML_TESTS_KINDS}"
    ((errs++))
  fi

  # Rule 16: external_deps[] version requirement shape (spec D-3's four kinds: a bare string, or a
  # map with url and an optional version of exactly one of from|exact|branch|revision). Nothing else
  # enforced this, so a value only SwiftPM would reject — an unquoted float, an unknown requirement
  # key, two requirement keys at once — reached Package.swift unchecked.
  for p in ${(f)upkgs}; do
    ext_n="$(wsyml::get ".packages[] | select(.name == \"$p\") | .external_deps | length" 2>/dev/null || echo 0)"
    for ((j = 0; j < ext_n; j++)); do
      ext_tag="$(wsyml::get ".packages[] | select(.name == \"$p\") | .external_deps[$j] | tag" 2>/dev/null || true)"
      [[ "$ext_tag" == '!!str' ]] && continue
      if [[ "$ext_tag" != '!!map' ]]; then
        print -u2 "$_path: package '$p' external dep #$j must be a URL string or a map with url"
        ((errs++))
        continue
      fi
      ext_url="$(wsyml::get ".packages[] | select(.name == \"$p\") | .external_deps[$j].url" 2>/dev/null || true)"
      if [[ -z "$ext_url" ]]; then
        print -u2 "$_path: package '$p' external dep #$j missing url"
        ((errs++))
        continue
      fi
      [[ "$(wsyml::get ".packages[] | select(.name == \"$p\") | .external_deps[$j] | has(\"version\")" 2>/dev/null || print -- false)" == true ]] || continue
      ver_tag="$(wsyml::get ".packages[] | select(.name == \"$p\") | .external_deps[$j].version | tag" 2>/dev/null || true)"
      case "$ver_tag" in
        '!!map')
          vkeys="$(wsyml::get ".packages[] | select(.name == \"$p\") | .external_deps[$j].version | keys | .[]" 2>/dev/null || true)"
          vkeys_arr=(${(f)vkeys})
          nvkeys=${#vkeys_arr[@]}
          if (( nvkeys != 1 )); then
            print -u2 "$_path: package '$p' external dep $ext_url version must have exactly one key (from|exact|branch|revision)"
            ((errs++))
            continue
          fi
          ver_key="${vkeys_arr[1]}"
          case "$ver_key" in
            from|exact|branch|revision) ;;
            *)
              print -u2 "$_path: package '$p' external dep $ext_url version key '$ver_key' must be one of from|exact|branch|revision"
              ((errs++))
              continue
              ;;
          esac
          if [[ "$ver_key" == from || "$ver_key" == exact ]]; then
            ver_val="$(wsyml::get ".packages[] | select(.name == \"$p\") | .external_deps[$j].version.\"$ver_key\"" 2>/dev/null || true)"
            if [[ ! "$ver_val" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
              print -u2 "$_path: package '$p' external dep $ext_url version.$ver_key '$ver_val' must match M.m.p"
              ((errs++))
            fi
          fi
          ;;
        '!!str'|'!!int'|'!!float')
          ver_val="$(wsyml::get ".packages[] | select(.name == \"$p\") | .external_deps[$j].version" 2>/dev/null || true)"
          if [[ ! "$ver_val" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            print -u2 "$_path: package '$p' external dep $ext_url version '$ver_val' must match M.m.p"
            ((errs++))
          fi
          ;;
        *)
          print -u2 "$_path: package '$p' external dep $ext_url version must be a string or a map"
          ((errs++))
          ;;
      esac
    done
  done

  # Project block validation (P-rules 1, 2, 3, 3a, 4-11, numbered in the order the code checks them)
  has_project="$(wsyml::get '.project | length' 2>/dev/null || echo 0)"
  if (( has_project > 0 )); then
    # P-rule 1: project.name regex
    proj_name="$(wsyml::get '.project.name' 2>/dev/null || echo '')"
    if [[ -z "$proj_name" ]]; then
      print -u2 "$_path: project.name is required when project block present"
      ((errs++))
    elif [[ ! "$proj_name" =~ ^[A-Za-z][A-Za-z0-9-]*$ ]]; then
      print -u2 "$_path: project.name '$proj_name' must match [A-Za-z][A-Za-z0-9-]*"
      ((errs++))
    fi

    # P-rule 2: project.apps keys ⊆ {ios, macos} (MVP)
    app_keys="$(wsyml::get '.project.apps | keys | .[]' 2>/dev/null || true)"
    if [[ -z "$app_keys" ]]; then
      print -u2 "$_path: project.apps must have at least 1 entry (ios|macos)"
      ((errs++))
    fi
    for ak in ${(f)app_keys}; do
      case "$ak" in
        ios|macos) ;;
        *)
          print -u2 "$_path: apps.$ak rejected (MVP supports ios|macos only)"
          ((errs++))
          ;;
      esac
    done

    # P-rule 3 + 3a: repo regex, uniqueness, no collision with package names.
    # Normalize short-form (string) to long-form ({repo: <string>}) implicitly via wsyml::get.
    for ak in ${(f)app_keys}; do
      [[ "$ak" =~ ^(ios|macos)$ ]] || continue
      # Try long-form first (.project.apps.<key>.repo), fall back to string-form (.project.apps.<key>).
      # yq tsv mode returns empty string (not map literal) for non-scalar values, so empty-string
      # guard below is sufficient — no need to detect map syntax in the string.
      app_repo="$(wsyml::get ".project.apps.$ak.repo" 2>/dev/null || true)"
      if [[ -z "$app_repo" ]]; then
        app_repo="$(wsyml::get ".project.apps.$ak" 2>/dev/null || true)"
      fi
      if [[ -z "$app_repo" ]]; then
        print -u2 "$_path: project.apps.$ak.repo is required"
        ((errs++))
        continue
      fi
      if [[ ! "$app_repo" =~ ^[A-Za-z][A-Za-z0-9._-]*$ ]]; then
        print -u2 "$_path: project.apps.$ak.repo '$app_repo' must match [A-Za-z][A-Za-z0-9._-]*"
        ((errs++))
      fi
      if (( ${+seen_repos[$app_repo]} )); then
        print -u2 "$_path: duplicate repo name '$app_repo' in project.apps"
        ((errs++))
      fi
      seen_repos[$app_repo]=1
      # P-rule 3a: collision with package names (Foundation populates `seen` with package names in rule 3)
      if (( ${+seen[$app_repo]} )); then
        print -u2 "$_path: repo name '$app_repo' collides with package name '$app_repo'"
        ((errs++))
      fi
    done

    # P-rule 4: project.apps.<key>.dir stays inside the workspace; the app repo sits at <root>/<dir>/<repo>.
    # P-rule 5: project.apps.<key>.git remotes are declared in top-level remotes[], URLs non-empty.
    for ak in ${(f)app_keys}; do
      [[ "$ak" =~ ^(ios|macos)$ ]] || continue
      v="$(wsyml::get ".project.apps.$ak.dir" 2>/dev/null || true)"
      if [[ -n "$v" && ( "$v" == /* || "$v" =~ '(^|/)\.\.(/|$)' ) ]]; then
        print -u2 "$_path: project.apps.$ak.dir must be relative and stay inside the workspace"
        ((errs++))
      fi
      git_keys="$(wsyml::get ".project.apps.$ak.git | keys | .[]" 2>/dev/null || true)"
      for k in ${(f)git_keys}; do
        if (( ! ${+remote_set[$k]} )); then
          print -u2 "$_path: project.apps.$ak uses unknown remote '$k' (declare in top-level remotes[])"
          ((errs++))
        fi
        v="$(wsyml::get ".project.apps.$ak.git.\"$k\"" 2>/dev/null || true)"
        if [[ -z "${v//[[:space:]]/}" ]]; then
          print -u2 "$_path: project.apps.$ak has empty git URL for remote '$k'"
          ((errs++))
        fi
      done
    done

    # P-rules 6-11: stack validation (per app)
    for ak in ${(f)app_keys}; do
      [[ "$ak" =~ ^(ios|macos)$ ]] || continue
      # P-rule 6: ui_framework
      v="$(wsyml::get ".project.apps.$ak.stack.ui_framework" 2>/dev/null || true)"
      if [[ -n "$v" && ! "$v" =~ ^(swiftui|uikit|appkit)$ ]]; then
        print -u2 "$_path: project.apps.$ak.stack.ui_framework '$v' must be swiftui|uikit|appkit"
        ((errs++))
      fi
      # P-rule 7: di
      v="$(wsyml::get ".project.apps.$ak.stack.di" 2>/dev/null || true)"
      if [[ -n "$v" && ! "$v" =~ ^(factory|swinject|manual-factory|plain)$ ]]; then
        print -u2 "$_path: project.apps.$ak.stack.di '$v' must be factory|swinject|manual-factory|plain"
        ((errs++))
      fi
      # P-rule 8: architecture; mvvm-coordinator is kept as a retired synonym of mvvm
      v="$(wsyml::get ".project.apps.$ak.stack.architecture" 2>/dev/null || true)"
      if [[ -n "$v" && ! "$v" =~ ^(mvvm|mvi|tca|viper|clean|mvc|mvvm-coordinator)$ ]]; then
        print -u2 "$_path: project.apps.$ak.stack.architecture '$v' must be mvvm|mvi|tca|viper|clean|mvc (mvvm-coordinator reads as mvvm)"
        ((errs++))
      fi
      # P-rule 9: async
      v="$(wsyml::get ".project.apps.$ak.stack.async" 2>/dev/null || true)"
      if [[ -n "$v" && ! "$v" =~ ^(async-await|combine|rxswift)$ ]]; then
        print -u2 "$_path: project.apps.$ak.stack.async '$v' must be async-await|combine|rxswift"
        ((errs++))
      fi
      # P-rule 10: tests. The app's own answer; absent, the app follows defaults.tests.
      v="$(wsyml::get ".project.apps.$ak.stack.tests" 2>/dev/null || true)"
      if [[ -n "$v" ]] && (( ! ${WSYML_TESTS_KINDS[(Ie)$v]} )); then
        print -u2 "$_path: project.apps.$ak.stack.tests '$v' must be ${(j:|:)WSYML_TESTS_KINDS}"
        ((errs++))
      fi
      # P-rule 11: min_platforms.<sub-platform> semver (M.m.p flexible: 1, 1.0, 1.0.0)
      mp_keys="$(wsyml::get ".project.apps.$ak.stack.min_platforms | keys | .[]?" 2>/dev/null || true)"
      for mpk in ${(f)mp_keys}; do
        [[ -z "$mpk" ]] && continue
        mpv="$(wsyml::get ".project.apps.$ak.stack.min_platforms.$mpk" 2>/dev/null || true)"
        if [[ -n "$mpv" && ! "$mpv" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
          print -u2 "$_path: project.apps.$ak.stack.min_platforms.$mpk '$mpv' must match semver M.m.p"
          ((errs++))
        fi
      done
    done
  fi

  if (( errs > 0 )); then
    print -u2 "$errs error(s)."
    return 2
  fi
  return 0
}
