<?php
namespace CG\Web;
use CG as r;
use CG\Db as db;
use CG\Util as u;

require_once __DIR__ . '/token.inc';

const DEMO_ACCOUNTS_PER_HOUR = 20; // per address
const DEMO_ACCOUNTS_PER_DAY = 500; // in all, so changing addresses cannot fill the database either
const DEMO_SOURCE = 'store app demo'; // marks the accounts the store app's demo sign-in made
const DEMO_PURGE_DAYS = 7; // a demo account nobody has used for this long is deleted (an app review can take several days)

/**
 * /cgpay/demo: the store app's demo sign-in (the identifier "demo" and password "pass" on its sign-in screen, which store reviewers use).
 * Makes a fresh individual demo account, with some play money and no MFA, and signs in as it.
 *   body: {label, deviceKey, ip}
 *   200 {token, uid, admin, accounts}; 404 {error: not-demo} anywhere but demo; 429 {error: flooding}
 * The accounts carry source DEMO_SOURCE. Unused ones are deleted like any other demo account (see purgeDemoAccounts()).
 */
function cgpayDemo() {
  if (($in = appIn()) === FALSE) return;
  if (!appDemo()) return appErr('not-demo', X_NOTFOUND);
  foreach (just('label deviceKey', $in, '') as $k => $v) $$k = is_scalar($v) ? (string) $v : '';
  $ip = $_SERVER['REMOTE_ADDR'];
  if (!\flood_is_allowed('cgpay_demo_account', DEMO_ACCOUNTS_PER_HOUR, HOUR_SECS, $ip) or !\flood_is_allowed('cgpay_demo_accounts', DEMO_ACCOUNTS_PER_DAY, DAY_SECS, 'all')) return appErr('flooding', X_TOOMANY);
  \flood_register_event('cgpay_demo_account', HOUR_SECS, $ip);
  \flood_register_event('cgpay_demo_accounts', DAY_SECS, 'all');

  $id = strtolower(u\randomString(8, 'lower'));
  $fullName = 'Demo ' . ucfirst(substr($id, 0, 5));
  $info = ray('dob helper floor pin community activated', strtotime('11/1/2002'), 1, -9999, '1234', DEMO_CTTY, now());
  $flags = u\bits('ok member confirmed carded ided debt');
  $email = "$id@example.com";
  list ($address, $city, $state, $zip) = u\parseAddr($postalAddr = '1 Demo St., Demoton, MA 01000');
  $state = r\stateNum($state);
  $info += compact(ray('fullName flags email postalAddr address city state zip')) + ['source' => DEMO_SOURCE] + ['name' => u\shortName($fullName), 'cardCode' => $cardCode = r\cardCode(), 'emailCode' => r\cardCode(), 'pass' => 'pass'];

  if (!$a = new r\Acct($info)) return appErr('failed', X_SYNTAX);
  foreach (ray(S_CARD) as $k) $a->stepDone($k);
  db\q('UPDATE users SET balance=1000 WHERE uid=:uid', ['uid' => $a->id]);
  return appVerify($a->id, NULL, $label, $deviceKey, TRUE);
}

/**
 * Delete the demo server's accounts that nobody has used for $days days: any account but the system ones, admins and the standard
 * test accounts (Abe One ... Ida Nine, among them the store reviewers' Bea Two, Citre and Eli Five). Used means created, signed in,
 * seen on the site, used by the store app or in a transaction. An account's transactions go first (the balance triggers take them off
 * the other side's balance too), then cg's own account deletion. Run daily on demo by admin/purgeDemo.php.
 * @return [[uid, fullName, error], ...]: each account it tried, error '' when deleted
 */
function purgeDemoAccounts($days = DEMO_PURGE_DAYS) {
  if (!appDemo()) return [];
  require_once R_ROOT . '/admin/admin.inc';
  $old = now() - $days * DAY_SECS;
  $keep = array_map(fn($l) => r\qo(TEST_QID_HD . $l)->id, str_split('ABCDEFGHI'));
  $used = 'SELECT uid FROM app_tokens WHERE lastUsed>=:old UNION SELECT e.uid FROM tx_entries_all e JOIN tx_hdrs_all h USING(xid) WHERE h.created>=:old';
  $uids = db\col('uid', 'users u', "uid>:UID_CANON9 AND uid<>:CGID AND uid NOT IN (:keep) AND NOT :IS_ADMIN AND uid NOT IN (SELECT uid FROM admins) AND GREATEST(created, access, login)<:old AND uid NOT IN ($used)", compact('old', 'keep'));

  foreach ($uids as $uid) {
    $nm = db\get('fullName', 'users', compact('uid'));
    $xids = db\col('DISTINCT xid', 'tx_entries_all', 'uid=:uid OR agentUid=:uid', compact('uid')) ?: [0];
    db\q('UPDATE tx_entries_all SET amount=0 WHERE deleted AND xid IN (:xids)', compact('xids')); // already off the balances: keeps the delete trigger from taking them off again
    foreach (ray('tx_entries_all tx_disputes_all tx_hdrs_all') as $t) db\q("DELETE FROM $t WHERE xid IN (:xids)", compact('xids'));
    \drupal_get_messages();
    $ok = \CG\Admin\deleteUid($uid) === TRUE;
    $res[] = [$uid, $nm, $ok ? '' : (strip_tags(join(' ', \drupal_get_messages()['error'] ?? [])) ?: 'not deleted')];
  }
  return $res ?? [];
}
