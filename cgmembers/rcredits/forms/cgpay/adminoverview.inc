<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/admin.inc';

/**
 * /cgpay/admin-overview: the counts on the admin dashboard's Overview (see admin.inc for who may ask).
 * Node also calls it first on every dashboard page, to learn whether the person signed in may see the dashboard.
 *   body: {ssid}
 *   200 {members: {total, active}, sponsees: {total}, transactions: {last30d}, grants: {pendingCount}}
 *   401 {error: bad-session}; 403 {error: not-allowed}
 */
function cgpayAdminOverview() {
  if (($in = appIn()) === FALSE or !adminWho($in)) return;
  $n = function ($table, $where) {return (int) db\get('COUNT(*)', $table, $where);};
  return exitJson([
    'members' => ['total' => $n('users', ':IS_MEMBER AND NOT :IS_CO'), 'active' => $n('users', ':IS_MEMBER AND :IS_OK AND NOT :IS_CO')],
    'sponsees' => ['total' => $n('u_company', ':COIS_SPONSORED')],
    'transactions' => ['last30d' => $n('txs', 'type=:E_PRIME AND created >= :NOW - 30 * :DAY_SECS')],
    'grants' => ['pendingCount' => $n('grants', 'received IS NULL')],
  ], X_OK);
}
