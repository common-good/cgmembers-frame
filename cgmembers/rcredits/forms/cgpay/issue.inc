<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Db as db;
use CG\Util as u;

require_once __DIR__ . '/token.inc';

/**
 * @file
 * Server-to-server: node has checked the store app's sign-in (password, flood control, passcode); make the token.
 *   POST {uid, label (device name), deviceKey, trust (this installation skips the passcode from now on), actFor (the
 *     account to act for first, e.g. a scanned company card's company)} with X-CG-Internal-Token
 *   200 {token, uid, admin, accounts, and account if actFor is one the member may act for} (see appIssue)
 *   400 missing uid; 403 {error: not-ok} for an account that may not sign in
 */
function cgpayIssue() {
  if (($in = appIn()) === FALSE) return;
  extract(just('uid label deviceKey trust actFor', $in, ''));
  if (!$uid = (int) $uid) return exitJust(X_SYNTAX);
  u\loga('in', compact(ray('uid label actFor')));
  if (!$a = r\acct($uid) or !$a->ok or $a->co) return appErr('not-ok', X_FORBIDDEN);
  $actFor = ((int) $actFor and appMayAct($uid, (int) $actFor)) ? (int) $actFor : NULL;
  return appIssue($uid, (string) $label, (string) $deviceKey, $trust and $trust !== '0', $actFor);
}
