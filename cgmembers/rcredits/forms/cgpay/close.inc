<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\DB as db;
use CG\Util as u;

require_once __DIR__ . '/tx.inc';

/**
 * @file
 * Closing an account at its member's request, from the store app and node's close-account page. The rules are Acct::close()'s,
 * which the Unsubscribe page uses too: an account with no transactions is deleted, any other is closed with its records kept.
 */

const CLOSE_LINK_SECS = DAY_SECS; // life of an emailed close link
const CLOSE_LINKS_PER_DAY = 3; // per account, so nobody can flood a member with them
const CLOSE_LINKS_PER_HOUR = 20; // per IP address

/**
 * /cgpay/close: say what closing the account would do, or close it.
 *   body: {token, actorId, password} (store app, for the account it acts for), {ssid, password} (signed in on node's website)
 *     or {code} (the link /cgpay/close-link emailed); check: true says what closing would do (no password needed);
 *     choice: donate or draw (see Acct::close()); a manager may close a company they manage
 *   200 {outcome, name, qid, co, balance, unpaid, last4}: outcome is Acct::closeOutcome()'s (check) or Acct::close()'s
 *   401 {error: bad-token | bad-session | bad-code | bad-password}; 403 {error: bad-actor | not-manager}; 429 {error: flooding}
 * On demo staff are not told: store reviewers try it there, and the daily purge removes demo accounts anyway.
 */
function cgpayClose() {
  global $mya;
  if (($in = appIn()) === FALSE) return;
  extract(just('code password check choice', $in, ''));
  if ($code !== '') {
    if (!$ray = u\decryRay((string) $code) or !$uid = (int) nni($ray, 'close') or nni($ray, 'expires', 0) < now() or !$mya = r\acct($uid)) return appErr('bad-code', X_UNAUTH);
  } else {
    if (!appWho($in)) return;
    if ($mya->id != $mya->agentId and !$mya->can(B_MANAGE)) return appErr('not-manager', X_FORBIDDEN);
    if (!$check) {
      $agentA = $mya->agentA;
      $sta = [];
      if (flooding($agentA->id, $sta, $err)) return appErr('flooding', X_TOOMANY);
      $ok = $agentA->passwordOkay((string) $password, 'pass', $err);
      updateFlood($sta, $ok, $err);
      if (!$ok) return appErr('bad-password', X_UNAUTH);
    }
  }

  $a = $mya;
  list ($outcome, $subs) = $a->closeOutcome();
  $res = ray('name qid co', $a->fullName, $a->mainQid, (bool) $a->co) + $subs;
  if (!$check) $outcome = $a->close($code !== '' ? t('from the emailed link') : t('in the app or on the website'), (string) $choice, appDemo() ? FALSE : []);
  return exitJson(compact('outcome') + $res, X_OK);
}

/**
 * /cgpay/close-link: email the account a link to node's close-account page, which works for CLOSE_LINK_SECS.
 *   body: {identifier (email, account ID or anything sign-in takes), ip}
 *   200 {ok: true} whether or not there is such an account, or it got too many links today (so the reply tells nobody who has an account)
 */
function cgpayCloseLink() {
  if (($in = appIn()) === FALSE) return;
  if (($identifier = trim((string) nni($in, 'identifier'))) === '') return exitJust(X_SYNTAX);
  closeLinkSend($identifier);
  return exitJson(['ok' => TRUE], X_OK);
}

/**
 * Email the close link to the account the identifier names, within the limits; or do nothing.
 */
function closeLinkSend($identifier) {
  if (!\flood_is_allowed('cgpay_close_link_ip', CLOSE_LINKS_PER_HOUR, HOUR_SECS)) return;
  \flood_register_event('cgpay_close_link_ip', HOUR_SECS);
  if (!$uid = appFind($identifier) or !$a = r\acct($uid) or $a->closed) return;
  if (!\flood_is_allowed('cgpay_close_link', CLOSE_LINKS_PER_DAY, DAY_SECS, $uid)) return;
  \flood_register_event('cgpay_close_link', DAY_SECS, $uid);

  $code = u\cryRay(['close' => $uid, 'expires' => now() + CLOSE_LINK_SECS]);
  $link = nodeUrl() . '/close-account?c=' . urlencode($code);
  r\rMail('close-link', $a, ray('qid fullName link', $a->mainQid, $a->fullName, $link));
}
