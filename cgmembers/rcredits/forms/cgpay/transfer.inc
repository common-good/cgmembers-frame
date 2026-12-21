<?php
namespace CG\Web;
use CG as r;

require_once __DIR__ . '/tx.inc';
include_once R_ROOT . '/forms/api.inc';
include_once R_ROOT . '/forms/get.inc';

/**
 * @file
 * Bank transfers for the dashboard's Transfer sheet, in the store app ({token, actorId}) and on node's website ({ssid}); see appWho().
 * The store app asks for a transfer through /cgpay/tx (the bank is the other account); the website through /cgpay/transfer. The rules are the Transfer Funds page's (transferErr).
 */

/**
 * /cgpay/transfer: the website asks for a transfer between the account and its bank.
 *   body: {ssid, amount, cat} (amount positive: from the bank, negative: to it; cat: the category, which a sponsored account chooses, as on the Transfer Funds page)
 *   200 {ok: true, message, xid} or {ok: false, message}; 400 no amount, or a category not offered; 401 {error: bad-session}
 */
function cgpayTransfer() {
  if (($in = appIn()) === FALSE) return;
  if (!is_numeric($amount = nni($in, 'amount')) or !$amount) return exitJust(X_SYNTAX);
  if (!appWho($in)) return;
  global $mya;
  $cats = transferCats($mya); $cat = (int) nni($in, 'cat');
  if ($cat and !isset($cats[$cat])) return exitJust(X_SYNTAX);
  if ($cats and !$cat) return exitJson(['ok' => FALSE, 'message' => t('Choose a category.')], X_OK);
  return bankRequest($mya, (float) $amount, NULL, $cat ?: NULL);
}

/**
 * The categories account $a chooses one from for a transfer to its bank: a sponsored account's expense categories (as the Transfer Funds page
 * offers them); none for other accounts.
 */
function transferCats($a) {return $a->sponsored ? fboCatChoices('OUT') : [];}

/**
 * /cgpay/transfer-cancel: cancel the account's transfer requests in one direction that have not gone to the bank yet.
 *   body: {token, actorId, way} or {ssid, way}; way: in or out (relative to Common Good)
 *   200 {ok: true, canceled: <how many>}; 400 bad way; 401, 403 as appWho()
 */
function cgpayTransferCancel() {
  if (($in = appIn()) === FALSE) return;
  if (!in($way = nni($in, 'way'), 'in out')) return exitJust(X_SYNTAX);
  if (!appWho($in)) return;
  global $mya;
  return exitJson(['ok' => TRUE, 'canceled' => count(cancelTransfers($mya, $way))], X_OK);
}

/**
 * /cgpay/bank-info: what the Transfer sheet needs, and the account's uid (node reads the rest of the dashboard's data itself).
 *   body: {token, actorId} or {ssid}
 *   200 {uid, hasBank, sponsored, bankId (the bank's account id, the other account of a transfer sent as a transaction), achMin, maxIn, maxOut (the most from and to the bank now),
 *     pendingIn, pendingOut, pendingOther (totals of the transfers on the way; in and out can be canceled, other is on its way in and cannot),
 *     cats: [{id, name}], the categories to choose one from for a transfer (a sponsored account's; none for others)}
 */
function cgpayBankInfo() {
  if (($in = appIn()) === FALSE) return;
  if (!appWho($in)) return;
  global $mya;
  $a = $mya;
  $maxOut = round($a->id == CGID ? transferAvail($a) : max(0, min($a->balance, transferAvail($a))), 2);
  $maxIn = (float) r\bankData()->maxDailyAchIn;
  $going = transfersInProcess($a);
  foreach (ray('in out other') as $k) $res['pending' . ucfirst($k)] = nni($going, $k, 0);
  $res['cats'] = []; foreach (transferCats($a) as $id => $name) $res['cats'][] = compact('id', 'name');
  return exitJson(['uid' => (int) $a->id, 'hasBank' => (bool) $a->hasBank, 'sponsored' => (bool) $a->sponsored, 'bankId' => r\acct(UID_BANK)->mainQid, 'achMin' => R_ACHMIN] + compact('maxIn', 'maxOut') + $res, X_OK);
}
