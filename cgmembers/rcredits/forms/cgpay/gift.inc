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
 * node has already written the new recurring gift (recursId), if any; this ends any earlier one (with its unpaid invoices; not the one for printed statements),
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

  $was = '';
  $msgs = [];
  if ($period != PER_1) foreach (db\rows('id, amount, period, periods', 'tx_timed', 'action=:ACT_PAY AND `from`=:uid AND `to`=:CGID AND end IS NULL AND id<>:recursId AND purpose<>\':STATEMENT_GIFT\'', $rule) as $r) {
    $was = u\fmtAmt($r->amount) . ' ' . r\recurDesc($r->period, $r->periods);
    r\endRule('tm', $r->id);
    say($k = 'prev gift canned');
    $msgs[] = tr($k);
  }

  if ($amount > 0) {
    [$ok, $msg] = $a->payGift($amount, $period, t('donation'), $recursId, $was, $honor, $honored);
    if (!$ok) return giftReply(FALSE, [$msg]);
    $msgs[] = $msg;
  }
  return giftReply(TRUE, $msgs);
}

/**
 * Reply with the messages for the member, as plain text.
 */
function giftReply($ok, $msgs) {
  $message = trim(preg_replace('/\s+/', ' ', strip_tags(str_replace(['</', '<br'], [' </', ' <br'], join(' ', $msgs)))));
  return exitJson(compact('ok', 'message'), X_OK);
}
