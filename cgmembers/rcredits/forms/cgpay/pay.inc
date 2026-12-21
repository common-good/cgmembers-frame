<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/tx.inc';
include_once R_ROOT . '/forms/api.inc';

include_once R_ROOT . '/forms/tx.inc';

/**
 * /cgpay/pay: a payment or charge from node's Pay and Charge form, checked and made as PHP's form makes it (txBad, txSend).
 *   body: {ssid, intent: pay|charge, uid, amount, purpose, isGift, isLoan, start, end, period, periods, cat}
 *     uid: the other account (from /cgpay/who); start, end: dates, empty for now and for never; periods, period: repeat every periods periods (0 for once)
 *     cat: the category, for an account that must choose one (see txCats)
 *   200 {ok: true, message, notes} or {ok: false, message, field, notes} (the input or the transaction refused): message is the outcome,
 *     notes anything else PHP said on the way, all plain text; field: the input to fix
 *   400 bad intent, account, purpose, period or category; 401 {error: bad-session}
 *   403 {error: forbidden} without the menu's permission (an account whose transactions get a category charges only through an admin, as on PHP's form)
 */
function cgpayPay() {
  if (($in = appIn()) === FALSE) return;
  extract(just('intent uid purpose period periods', $in, ''));
  if (!in($intent, 'pay charge') or !(int) $uid or trim((string) $purpose) === '' or (int) $periods < 0 or ((int) $periods and !in($period, PERIODS))) return exitJust(X_SYNTAX);
  if (!appWho($in)) return;
  global $mya, $channel;
  $channel = TX_WEB;
  $paying = ($intent == 'pay');
  if (!r\access($paying ? 'buy ok' : 'sell ok') or (!$paying and r\hasCats($mya->uid) and !$mya->admNonmemberTx)) return appErr('forbidden', X_FORBIDDEN);
  $cats = txCats($paying); $cat = (int) nni($in, 'cat');
  if ($cat and !isset($cats[$cat])) return exitJust(X_SYNTAX);
  if (!$a = r\acct((int) $uid) or $a->id == $mya->id or ($paying and !$a->ok)) return payReply(FALSE, t('That account is not one you can %intent.', compact('intent')), 'uid');

  if ($cats and !$cat) return payReply(FALSE, t('Choose a category.'), 'cat');

  $tx = just('amount start end period isGift isLoan', $in, NULL) + ['periods' => (int) $periods, 'purpose' => trim($purpose), 'paying' => $paying];
  if ($cat) $tx['cat'] = $paying ? [$cat, NULL] : [NULL, $cat]; // as formTx_submit
  if ($bad = txBad($tx)) return payReply(FALSE, tr($bad[0]), $bad[1]);
  [$ok, $msg] = txSend($tx, $a->id);
  return payReply($ok, $msg);
}

/**
 * Reply with the outcome and whatever else was said while making it (taken, so the messages wait in no session; the feature tests keep theirs).
 */
function payReply($ok, $message, $field = NULL) {
  $notes = [];
  foreach ((test() ? nni($_SESSION, 'messages') : \drupal_get_messages()) ?: [] as $msgs) foreach ($msgs as $m) {
    if (!str_starts_with($m, '<pre class="test-')) $notes[] = plainMsg($m); // not the feature tests' own output, which would nest each reply in the next
  }
  return exitJson(['ok' => $ok, 'message' => plainMsg($message)] + ($field ? compact('field') : []) + compact('notes'), X_OK);
}
