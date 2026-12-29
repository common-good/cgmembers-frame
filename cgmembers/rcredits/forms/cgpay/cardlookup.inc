<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Db as db;
use CG\Util as u;
use CG\QR as qr;

require_once __DIR__ . '/lookup.inc';

/**
 * @file
 * Server-to-server: the account a scanned member card signs the store app in to, for node's card sign-in.
 *   POST {qr (the card's QR text)} with X-CG-Internal-Token
 *   200 {the cardholder's signin info as /cgpay/lookup gives it, actFor (the card's account to act for first, or null), demo (this server is demo)}
 *   401 {error: bad-card}; 406 {error: wrong-kind} (a test card here, or a real card on demo); 403 {error: admin-card} (the cardholder is an administrator, see appCardOk)
 * A company card names its cardholder, acting for the company. node decides whether the card alone is enough (demo only)
 * and counts bad cards against the address.
 */
function cgpayCardLookup() {
  if (($in = appIn()) === FALSE) return;
  $qr = trim(is_scalar($s = nni($in, 'qr')) ? (string) $s : '');
  include_once R_ROOT . '/cg-qr.inc';

  $demo = appDemo();
  if (!qr\qid($qr, $code, $isTestCard)) return appErr('bad-card', X_UNAUTH);
  if ((bool) $isTestCard !== $demo) return appErr('wrong-kind', X_DENIED); // from the QR's form alone, before any lookup, so it tells nothing about the account
  if (!$a = qr\acct($qr, TRUE) or !$holder = r\acct($a->agentId)) return appErr('bad-card', X_UNAUTH);
  if (!appCardOk($holder)) return appErr('admin-card', X_FORBIDDEN);
  $actFor = ($a->ok and appMayAct($a->agentId, $a->id)) ? (int) $a->id : NULL; // the card may be older than a change of permission
  return exitJson(signinInfo($holder) + compact('actFor', 'demo'), X_OK);
}
