<?php
namespace CG\Web;
use CG as r;
use CG\Backend as be;
use CG\Db as db;

require_once __DIR__ . '/tx.inc';

/**
 * /cgpay/undo: undo a transaction by its id, from the store app (any transaction of the account, not only one it sent) or from node's website.
 *   body: {token, actorId, xid} (the app) or {ssid, xid} (the website, see appWho())
 *   200 {ok, outcome, message}, outcome: reversed (with xid, the reversal's), requested (a refund request, with nvid) or disputed; or {ok: false, message} (already undone, not allowed)
 *   400 no xid; 401 {error: bad-token | bad-session}; 403 {error: bad-actor}; 404 {error: no-tx | bank}
 * The rule is be\undoTx's: money that came to the account goes back at once; a payment it made goes back at once within UNDO_WINDOW when the payee's
 * balance covers it, else the payee gets a refund request; a charge someone else made on it is disputed. A bank transfer is canceled instead (on the Transfer sheet).
 */
function cgpayUndo() {
  global $mya;
  if (($in = appIn()) === FALSE) return;
  if (!$xid = (int) nni($in, 'xid')) return exitJust(X_SYNTAX);
  if (!appWho($in)) return;
  if (!$tx = r\Tx::read($xid) or !in($mya->id, [$tx->uid1, $tx->uid2])) return appErr('no-tx');
  if ($tx->banking or $tx->outer) return appErr('bank');

  $z = be\undoTx($mya, $xid);
  $message = trim(html_entity_decode(strip_tags($z->msg), ENT_QUOTES));
  if (!$z->ok) return exitJson(['ok' => FALSE, 'message' => $message], X_OK);
  if ($rxid = db\get('xid', 'tx_hdrs', 'reversesXid=:xid', compact('xid'))) $res = ['outcome' => 'reversed', 'xid' => (int) $rxid];
  elseif ($nvid = db\get('nvid', 'tx_requests', 'reversesXid=:xid ORDER BY nvid DESC', compact('xid'))) $res = ['outcome' => 'requested', 'nvid' => (int) $nvid];
  else $res = ['outcome' => 'disputed'];
  return exitJson(['ok' => TRUE] + $res + compact('message'), X_OK);
}
