#!/bin/bash
# cap3.sh - deploy main to main, main-standby, beta, beta-standby, then demo, stopping at the first failure.
# Usage: cap3.sh [-n] [cg|cgpay|both] [first-stage]    default: both, from main; -n only checks and lists
# Deploys from the folders cg-deploy and cgpay-deploy beside this one's repo, which must have no local changes;
# they are moved up to origin/main first. At each stage cg is deployed before cgpay.
# A cg migration must have reached standby before main-standby: if not, cap fails there and this stops.
# Wait, then rerun from main-standby. This file is the same in cg and cgpay.

stages="main main-standby beta beta-standby demo"

die() { printf '\nSTOPPED: %s\n' "$*"; exit 1; }

# Fetch, refuse local changes, and put the folder exactly on origin/main (a checked-out branch is never moved)
ready() {
  local d=$1 changes
  [ -e "$d/.git" ] || die "there is no deploy folder $d"
  git -C "$d" fetch -q origin || die "cannot fetch in $d"
  changes=$(git -C "$d" status --porcelain --ignore-submodules=all) || die "git status failed in $d"
  [ -z "$changes" ] || die "local changes in $d:"$'\n'"$changes"
  if [ "$(git -C "$d" rev-parse HEAD)" != "$(git -C "$d" rev-parse origin/main)" ]; then
    git -C "$d" symbolic-ref -q HEAD >/dev/null && die "$d is on a branch that is not at origin/main"
    git -C "$d" merge-base --is-ancestor HEAD origin/main || die "$d has commits that are not in origin/main"
    if [ "$dry" ]; then echo "  (would update $d to origin/main)"
    else git -C "$d" checkout -q --detach origin/main || die "cannot update $d"
    fi
  fi
  echo "  main is $(git -C "$d" log -1 --format='%h %s' origin/main)"
}

# Deploy one repo to one stage. Ruby's logger locks a log file that it has to create, and on the WSL share that
# fails (rb_file_flock), so make the file first; should that error still come, try once more. Cap's error
# output is held until the stage ends, to be searched for it.
deploy() {
  local r=$1 s=$2 err rc try
  err=$(mktemp) || die "cannot make a temporary file"
  for try in 1 2; do
    # Nothing to type: CAP_MAIN makes config/deploy.rb take main without asking, and with no input an older
    # deploy.rb takes the default of its branch prompt, which is main
    (cd "../$r-deploy" && mkdir -p log && touch log/capistrano.log &&
      CAP_MAIN=1 bundle exec cap "$s" deploy </dev/null 2>"$err")
    rc=$?
    cat "$err" >&2
    [ $rc != 0 ] && [ $try = 1 ] && grep -q rb_file_flock "$err" || break
    printf '\nThe log file could not be locked; trying %s to %s once more.\n' "$r" "$s"
  done
  rm -f "$err"
  return $rc
}

main() {
  cd "$(dirname "${0//\\//}")" || die "cannot find my own folder"
  local dry= what=both from repos r s started=
  [ "$1" = -n ] && dry=1 && shift
  case $1 in cg|cgpay|both) what=$1; shift ;; esac
  from=${1:-main}
  [[ $# -le 1 && " $stages " == *" $from "* ]] || die "usage: cap3.sh [-n] [cg|cgpay|both] [first-stage], stages: $stages"
  repos=$what
  [ $what = both ] && repos="cg cgpay"

  for r in $repos; do # check every folder before deploying anything
    echo "Checking $r-deploy ..."
    ready "../$r-deploy"
  done

  for s in $stages; do
    [ $s = "$from" ] && started=1
    [ "$started" ] || continue
    for r in $repos; do
      printf '\n==========  %s to %s  ==========\n' "$r" "$s"
      [ "$dry" ] && continue
      deploy "$r" "$s" ||
        die "$r $s failed; nothing after it was deployed. Fix it, then rerun from there with these arguments: $what $s"
    done
  done
  if [ "$dry" ]; then printf '\nDry run: nothing was deployed.\n'
  else printf '\nDONE: %s deployed from %s through demo.\n' "$what" "$from"
  fi
}

[ -t 0 ] && trap 'read -rp "Press Enter to close..."' EXIT
main "$@"
exit
