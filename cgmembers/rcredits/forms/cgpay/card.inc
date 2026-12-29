<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\QR as qr;

require_once __DIR__ . '/token.inc';

/**
 * /cgpay/card: sign the store app in by a scanned member card, when the app switches to or from demo.
 *   body: {qr (the card's QR text), password (the cardholder's; not needed on demo), skipMfa (honored only on demo), label, deviceKey, ip}
 *   200 {token, uid, admin, accounts, account (the account the card is for, to act for first)} or {mfa: <handle>}, as for /cgpay/signin
 *   401 {error: bad-card | bad-login | password-needed}, 406 {error: wrong-kind} (a test card here, or a real card on demo), 429 and 403 as for /cgpay/signin
 *   403 {error: admin-card}: an administrator signs in with the password only (see appCardOk)
 * A company card signs in its cardholder, acting for the company. On demo the card alone is enough, since demo money is
 * not real; elsewhere the cardholder's password is needed too, so a card alone never opens a real account.
 */
function cgpayCard() {
  if (($in = appIn()) === FALSE) return;
  foreach (just('qr password skipMfa label deviceKey', $in, '') as $k => $v) $$k = is_scalar($v) ? (string) $v : '';
  include_once R_ROOT . '/cg-qr.inc';

  $sta = [];
  if (w\ipFlooding($sta, $err)) return appErr('flooding', X_TOOMANY); // before the card lookup, so a blocked address learns nothing about cards
  $qr = trim($qr);
  $demo = appDemo();
  if (!qr\qid($qr, $code, $isTestCard)) {w\updateFlood($sta, FALSE); return appErr('bad-card', X_UNAUTH);}
  if ((bool) $isTestCard !== $demo) return appErr('wrong-kind', X_DENIED); // from the QR's form alone, before any lookup, so it tells nothing about the account
  if (!$a = qr\acct($qr, TRUE)) {w\updateFlood($sta, FALSE); return appErr('bad-card', X_UNAUTH);} // counts against the address, so card codes cannot be guessed
  if (!appCardOk(r\acct($a->agentId))) return appErr('admin-card', X_FORBIDDEN);
  if (!$demo and $password === '') return appErr('password-needed', X_UNAUTH);
  $actFor = ($a->ok and appMayAct($a->agentId, $a->id)) ? $a->id : NULL; // the card may be older than a change of permission
  return appVerify($a->agentId, $demo ? NULL : $password, $label, $deviceKey, $demo and $skipMfa and $skipMfa !== '0', $actFor);
}
