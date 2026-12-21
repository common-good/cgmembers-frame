<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Db as db;
use CG\Util as u;

require_once __DIR__ . '/token.inc';

/**
 * /cgpay/trust: whether the member trusts the browser with this device key (signing in there skips the emailed passcode),
 * after trusting it or not. For the node app's This device page, which sees the browser's cgDevice cookie.
 *   POST {uid (the signed-in member, not an account they act for), key, trust (optional: 1 or 0)} with X-CG-Internal-Token
 *   200 {trusted}; 400 for a bad uid, key or trust
 */
function cgpayTrust() {
  if (($in = appIn()) === FALSE) return;
  extract(just('uid key trust', $in, NULL));
  if (!(int) $uid or !r\acct((int) $uid) or !is_string($key) or !preg_match('/^[0-9a-f]{64}$/', $key) or !in_array($trust, [NULL, TRUE, FALSE, 1, 0, '1', '0'], TRUE)) return exitJust(X_SYNTAX);
  return exitJson(['trusted' => w\keyTrust((int) $uid, $key, isset($trust) ? (bool) $trust : NULL)], X_OK);
}
