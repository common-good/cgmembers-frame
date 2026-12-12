<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/admin.inc';

/**
 * /cgpay/admin-members: one page of the member accounts (not companies), oldest first, for the admin dashboard (see admin.inc for who may ask).
 *   body: {ssid, limit (1-100, default 25), offset (default 0), q (optional: part of the name or short name)}
 *   200 {items: [{uid, qid, name, created, balance, active}, ...], total (all that match), limit, offset}
 *   401 {error: bad-session}; 403 {error: not-allowed}
 */
function cgpayAdminMembers() {
  if (($in = appIn()) === FALSE or !adminWho($in)) return;
  list ($limit, $offset) = adminPage($in);
  $where = ':IS_MEMBER AND NOT :IS_CO';
  $subs = [];
  if ($q = trim((string) nni($in, 'q'))) {
    $where .= ' AND (fullName LIKE :q OR name LIKE :q)';
    $subs['q'] = '%' . addcslashes($q, '%_\\') . '%';
  }
  $total = (int) db\get('COUNT(*)', 'users', $where, $subs);
  $items = [];
  foreach (db\col('uid', 'users', "$where ORDER BY uid LIMIT $limit OFFSET $offset", $subs) as $uid) {
    $a = r\acct($uid);
    $items[] = ['uid' => (int) $uid, 'qid' => $a->mainQid, 'name' => $a->bestName, 'created' => (int) $a->created, 'balance' => (float) $a->balance, 'active' => (bool) $a->ok];
  }
  return exitJson(compact(ray('items total limit offset')), X_OK);
}
