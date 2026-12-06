<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/token.inc';

/**
 * /cgpay/gift: the payment part of a gift to Common Good from the node donate page, as formPay_submit does it.
 * node has already written the new recurring gift (recursId), if any; this ends any earlier one (with its unpaid invoices),
 * pays (for an account not active yet, an approved invoice paid when it has funds), and sends PHP's notices.
 *   body: {uid, amount, period, recursId, honor, honored}
 *   200 {ok: true, message}: message is the text for the member; 200 {ok: false, message} when the payment fails; 400 for bad input
 */
function cgpayGift() {
  if (($in = appIn()) === FALSE) return;
  extract(just('uid amount period recursId honor honored', $in, ''));
  $recursId = (int) $recursId ?: NULL;
  $rule = ray('uid recursId', (int) $uid, (int) $recursId);
  if (!(int) $uid or !$a = r\acct((int) $uid) or !is_numeric($amount) or $amount < 0 or !in($period, PERIODS)
  or ($recursId and !db\exists('tx_timed', 'id=:recursId AND `from`=:uid AND `to`=:CGID AND end IS NULL', $rule))) return exitJust(X_SYNTAX);

  $info = ray('payer payee amount period created lastTx invoiced', $a->id, CGID, $amount, $period, now(), 0, 0);
  $was = t('no previous recurring donation');
  if ($period != PER_1) foreach (db\rows('id, amount, period, periods', 'tx_timed', 'action=:ACT_PAY AND `from`=:uid AND `to`=:CGID AND end IS NULL AND id<>:recursId', $rule) as $r) {
    $was = u\fmtAmt($r->amount) . ' ' . r\recurDesc($r->period, $r->periods);
    r\endRule('tm', $r->id);
    say('prev gift canned');
  }

  if ($amount > 0) {
    $item = t('donation');
    $z = $a->payApproved(CGID, $amount, $item, FOR_NONGOODS, ray('for button gift', 'donate', FALSE, TRUE), $recursId);
    if (!$z->ok) return giftReply(FALSE, tr($z->index, $z->subs));
    if ($a->ok and $xid = nni($z->subs, 'xid')) {
      $a->tellOut('gift sent', ray('amount who', u\fmtAmt($amount), r\acct(CGID)->fullName));
      $nm = $a->fullName;
      $honored = $honored ? ray('uid honor honored', $a->id, $honor, $honored) : '';
      r\tellCAdmin('gift', $info + compact(ray('nm was honored')));
      be\thanks($xid, $item);
    } else say('gift transfer later');
  }
  return giftReply(TRUE);
}

/**
 * Reply with the messages said so far (taken off the session queue), as plain text after $msg, if any.
 */
function giftReply($ok, $msg = '') {
  $msgs = array_merge(...array_values(\drupal_get_messages() ?: [[]]));
  $message = trim(preg_replace('/\s+/', ' ', strip_tags(str_replace(['</', '<br'], [' </', ' <br'], join(' ', array_filter([$msg, ...$msgs]))))));
  return exitJson(compact('ok', 'message'), X_OK);
}
