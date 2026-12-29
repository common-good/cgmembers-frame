<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/gift.inc';

/**
 * /cgpay/statement-gift: start (and pay the first of) or end an account's monthly donation for printed statements, as chosen on
 * node's preferences page. Nothing happens if it is already so.
 *   body: {uid, on}
 *   200 {ok, message} as for /cgpay/gift; 400 for a bad uid
 */
function cgpayStatementGift() {
  if (($in = appIn()) === FALSE) return;
  extract(just('uid on', $in, ''));
  if (!(int) $uid or !$a = r\acct((int) $uid)) return exitJust(X_SYNTAX);
  [$ok, $msg] = $a->statementGift((bool) $on);
  return giftReply($ok, [$msg]);
}
