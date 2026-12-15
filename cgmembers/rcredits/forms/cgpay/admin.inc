<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/token.inc';

/**
 * @file
 * What node's admin dashboard endpoints (/cgpay/admin-overview, /cgpay/admin-members, /cgpay/admin-sponsees) share.
 * The dashboard is for the people PHP's Stats and Sponsored Accounts pages are for: admins with the region and seeAccts permissions.
 */

/**
 * Return the signed-in admin named by the call's live-site session ({ssid}), or reply 401 (no session) or 403 (not allowed) and return NULL.
 * The admin is the person signed in (sessions.uid), whatever account they are acting for.
 */
function adminWho($in) {
  $row = ($ssid = (string) nni($in, 'ssid')) ? db\row('sessions', 'ssid=:ssid', compact('ssid')) : NULL;
  if ($row and $row->appToken and !appSessionRow($row->appToken)) $row = NULL;
  if (!$row or !$uid = (int) $row->uid or !$a = r\acct($uid)) {appErr('bad-session', X_UNAUTH); return NULL;}
  if (!$a->admRegion or !$a->admSeeAccts) {appErr('not-allowed', X_FORBIDDEN); return NULL;}
  return $a;
}

/**
 * Return [limit, offset] for a page of a list: limit 1-100 (default 25), offset at least 0.
 */
function adminPage($in) {
  $limit = is_numeric($n = nni($in, 'limit')) ? max(1, min(100, (int) $n)) : 25;
  $offset = is_numeric($n = nni($in, 'offset')) ? max(0, (int) $n) : 0;
  return [$limit, $offset];
}
