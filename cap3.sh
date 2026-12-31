#!/bin/bash
# cap3.sh - deploy main to main, main-standby, beta, beta-standby, then demo, stopping at the first failure.
# Usage: cap3.sh [-n] [cg|cgpay|both] [first-stage]    default: both, from main
# Deploys from its own clones, cap3/cg and cap3/cgpay in your home folder (or in $CAP3_DIR), which it makes and
# keeps at origin/main, with their Ruby gems. -n does all of that and loads Capistrano, but deploys nothing.
# At each stage cg is deployed before cgpay.
# A cg migration must have reached standby before main-standby: if not, cap fails there and this stops.
# Wait, then rerun from main-standby. This file is the same in cg and cgpay.

stages="main main-standby beta beta-standby demo"
home=${CAP3_DIR:-$HOME/cap3}
github=${CAP3_GITHUB:-https://github.com/common-good}

# A newer C compiler refuses to build these two gems against an older Ruby (only matters where they get built)
for g in BCRYPT_PBKDF ED25519; do export BUNDLE_BUILD__$g=--with-cflags=-Wno-error=incompatible-pointer-types; done

die() { printf '\nSTOPPED: %s\n' "$*"; exit 1; }

# Make or update the folder that a repo is deployed from, and check that Capistrano starts there. It is a clone of
# its own, so no other work can move or remove it. bundle install may rewrite Gemfile.lock for this machine's Ruby
# (which only affects the deploy tool here), so changes to that file are expected.
ready() {
  local r=$1 d=$home/$1 repo=cgpay changes
  [ $r = cg ] && repo=cgmembers-frame
  if [ ! -e "$d" ]; then
    echo "  making $d (first run on this computer)"
    git clone -q -c core.autocrlf=false "$github/$repo.git" "$d" || die "cannot clone $repo into $d"
  fi
  git -C "$d" fetch -q origin || die "cannot fetch in $d"
  changes=$(git -C "$d" status --porcelain -- . ':!Gemfile.lock') || die "git status failed in $d"
  [ -z "$changes" ] || die "local changes in $d:"$'\n'"$changes"
  if [ "$(git -C "$d" rev-parse HEAD)" != "$(git -C "$d" rev-parse origin/main)" ]; then
    git -C "$d" checkout -q -f --detach origin/main || die "cannot update $d"
  fi
  echo "  main is $(git -C "$d" log -1 --format='%h %s')"
  cd "$d" || die "cannot enter $d"
  mkdir -p log
  if ! bundle check >/dev/null 2>&1; then
    echo "  installing Ruby gems"
    bundle install || die "bundle install failed in $d"
  fi
  bundle exec ruby -e 'require "capistrano/all"; require "net/ssh"; require "ed25519"; require "bcrypt_pbkdf"' ||
    die "Capistrano and its SSH gems do not load in $d"
}

main() {
  local dry= what=both from repos r s started=
  [ "$1" = -n ] && dry=1 && shift
  case $1 in cg|cgpay|both) what=$1; shift ;; esac
  from=${1:-main}
  [[ $# -le 1 && " $stages " == *" $from "* ]] || die "usage: cap3.sh [-n] [cg|cgpay|both] [first-stage], stages: $stages"
  repos=$what
  [ $what = both ] && repos="cg cgpay"

  ruby -v || die "Ruby is not installed, or not on the path"
  mkdir -p "$home" && home=$(cd "$home" && pwd) || die "cannot make $home"
  for r in $repos; do # check every folder before deploying anything
    echo "Checking $r ..."
    ready $r
  done

  for s in $stages; do
    [ $s = "$from" ] && started=1
    [ "$started" ] || continue
    for r in $repos; do
      printf '\n==========  %s to %s  ==========\n' "$r" "$s"
      [ "$dry" ] && continue
      # Nothing to type: CAP_MAIN makes config/deploy.rb take main without asking, and with no input an older
      # deploy.rb takes the default of its branch prompt, which is main
      (cd "$home/$r" && CAP_MAIN=1 bundle exec cap "$s" deploy </dev/null) ||
        die "$r $s failed; nothing after it was deployed. Fix it, then rerun from there with these arguments: $what $s"
    done
  done
  if [ "$dry" ]; then printf '\nDry run: everything is ready; nothing was deployed.\n'
  else printf '\nDONE: %s deployed from %s through demo.\n' "$what" "$from"
  fi
}

[ -t 0 ] && trap 'read -rp "Press Enter to close..."' EXIT
main "$@"
exit
