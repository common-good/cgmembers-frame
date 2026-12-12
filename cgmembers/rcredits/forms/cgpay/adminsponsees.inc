<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/admin.inc';

/**
 * /cgpay/admin-sponsees: one page of the fiscally sponsored accounts, oldest first, with their grant totals, for the admin dashboard (see admin.inc for who may ask).
 *   body: {ssid, limit (1-100, default 25), offset (default 0)}
 *   200 {items: [{uid, qid, name, legalName, balance, expectedGrantsTotal, receivedGrantsTotal, lastActivity}, ...], total, limit, offset}
 *   401 {error: bad-session}; 403 {error: not-allowed}
 */
function cgpayAdminSponsees() {
  if (($in = appIn()) === FALSE or !adminWho($in)) return;
  list ($limit, $offset) = adminPage($in);
  $where = ':COIS_SPONSORED';
  $total = (int) db\get('COUNT(*)', 'u_company', $where);
  $items = [];
  foreach (db\col('uid', 'u_company', "$where ORDER BY uid LIMIT $limit OFFSET $offset") as $uid) {
    $a = r\acct($uid);
    $sum = function ($received) use ($uid) {return (float) db\get('COALESCE(SUM(amount), 0)', 'grants', "uid=:uid AND received IS $received NULL", compact('uid'));};
    $items[] = ['uid' => (int) $uid, 'qid' => $a->mainQid, 'name' => $a->bestName, 'legalName' => (string) $a->legalName, 'balance' => (float) $a->balance,
      'expectedGrantsTotal' => $sum(''), 'receivedGrantsTotal' => $sum('NOT'),
      'lastActivity' => (int) db\get('COALESCE(MAX(created), 0)', 'txs', 'uid1=:uid OR uid2=:uid', compact('uid'))];
  }
  return exitJson(compact(ray('items total limit offset')), X_OK);
}
