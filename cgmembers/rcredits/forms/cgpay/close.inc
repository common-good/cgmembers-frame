<?php
namespace CG\Web;
use CG as r;
use CG\DB as db;
use CG\Util as u;

require_once __DIR__ . '/token.inc';

/**
 * /cgpay/close: a member asks, in the store app, to close the account they signed in to.
 *   body: {token}; 200 {ok: true}; 401 {error: bad-token}; 404 {error: no-account}
 * Nothing is closed here. Like a request from the Unsubscribe page, it goes to the account's community administrator, with the balance and
 * the number of approved payments not yet paid, so staff settle those and then close the account. On demo nobody is told: store reviewers
 * try it there, and the daily purge removes demo accounts anyway.
 */
function cgpayClose() {
  if (($in = appIn()) === FALSE) return;
  if (!$row = appRow(nni($in, 'token'))) return;
  if (!$a = r\acct((int) $row->uid)) return appErr('no-account');
  if (!appDemo()) {
    $a->update('notes', r\stampNote(t('ZAP requested in the app')) . $a->notes);
    $balance = u\fmtAmt($a->balance);
    $unpaid = db\count('tx_requests', 'payer=:id AND status=:TX_APPROVED', ['id' => $a->id]);
    r\tellCAdmin(t('%nm asks to close the account (%qid)', 'nm qid', $a->fullName, $a->mainQid), compact(ray('balance unpaid')), $a->id);
  }
  return exitJson(['ok' => TRUE]);
}
