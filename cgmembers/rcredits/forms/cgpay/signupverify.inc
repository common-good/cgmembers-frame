<?php
namespace CG\Web;
use CG as r;
use CG\Db as db;
use CG\Util as u;

require_once __DIR__ . '/token.inc';

/**
 * @file
 * Companion to /cgpay/signup: the member enters the verification code they
 * received by email AND picks a real password. The code is `R_CODE_LEN` (32)
 * characters, so it is not something anyone types - the email link pastes the
 * `?code=...&qid=...` into the verify page URL. On success this endpoint:
 *   1. verifies the shared secret
 *   2. looks up the account by `uid` (same-tab flow) or `qid` (email-link flow)
 *   3. refuses an already-signed account so a stale code can't seize it
 *   4. checks the code against the account's oneTimePass, with flood control
 *   5. requires a strong password and the Agreement (unless the member accepted it at signup)
 *   6. stores the chosen password (Acct::update1 hashes it) and clears oneTimePass
 *   7. marks the account signed + agree + verifyemail
 *   8. creates a session for the account (same shape as /cgpay/sso)
 *   9. returns the SSO cookie values so the node app can set them on the browser, and where the member goes next (next: the first step left)
 *
 * The two-endpoint split is deliberate: node owns the verify-code UI and the
 * password-setup UI as separate pages, so each one has room to grow (e.g.
 * password strength meter, resend-code button) without widening a monster endpoint.
 */
function cgpaySignupVerify() {
  if (($body = appIn()) === FALSE) return; // also takes the member's address (ip) from node, for flood control

  $uid         = (int) nni($body, 'uid');
  $qid         = trim((string) nni($body, 'qid'));
  $code        = trim((string) nni($body, 'code'));
  $newPassword = (string) nni($body, 'newPassword');
  $accepted    = (bool) nni($body, 'agreementAccepted');

  if ($code === '' || $newPassword === '') return exitJust(X_SYNTAX);
  if (!$uid && $qid === '') return exitJust(X_SYNTAX);
  // Match the node proxy's minimum (web/src/routes/api/signup-verify/+server.ts)
  // so a browser that skips client validation still gets a sane message. mb_strlen,
  // not strlen, so a multi-byte password is not under-counted by its UTF-8 byte length.
  if (mb_strlen($newPassword) < 8) return exitJson(['errors' => ['newPassword' => t('Password must be at least 8 characters.')]], X_SYNTAX);

  // Accept either a uid (node has it from sessionStorage during the same-tab flow)
  // or a qid (from the ?qid=... in the verification email link, which may open in
  // a different tab/device where sessionStorage is empty). r\acct() takes either.
  $a = $uid ? r\acct($uid) : r\acct(mb_strtoupper($qid));
  if (!$a) return exitJust(X_NOTFOUND);
  // In the qid-only flow (email link opened in a fresh tab/device), the request
  // has qid but no uid, so $uid stays 0. The session + r_boxes row + response
  // all need the real uid, so resolve it from the account now that we have it.
  $uid = (int) $a->id;

  // Refuse if this account has already completed the signup/agreement step.
  // Without this check, a stale oneTimePass (for example, a password-reset code
  // issued to an already-active member) would be enough to overwrite `signed`,
  // the password, and the session on an existing account. The password-reset
  // flow lives at /cgpay/reset-verify instead.
  if ((int) $a->signed > 0) {
    return exitJson(['errors' => ['code' => t('That code is wrong or has expired.')]], X_SYNTAX);
  }

  // Verify the code against the account's one-time pass, with the same flood control as the legacy verifyemail step.
  // No check that the account is approved (ok): a new account never is yet.
  $sta = [];
  if (flooding($uid, $sta, $err)) return exitJson(['errors' => ['code' => $err]], X_TOOMANY);
  $codeOk = $a->passwordOkay($code, '', $err);
  updateFlood($sta, $codeOk);
  if (!$codeOk) return exitJson(['errors' => ['code' => t('That code is wrong or has expired.')]], X_SYNTAX);
  if (!u\okPass($newPassword, $a->admin, u\pwAvoid($a))) return exitJson(['errors' => ['newPassword' => tr('weak pass')]], X_SYNTAX);
  if (!$accepted and !$a->stepIsDone('agree')) return exitJson(['errors' => ['agreementAccepted' => t('You must agree to the Common Good Agreement to continue.')]], X_SYNTAX);

  // Store the real password and clear the one-time pass so the code can't be
  // reused. Acct::update1() hashes `pass` for us via r\passHash (see acct.class);
  // hashing again here would store a hash-of-a-hash and the member could never
  // sign in. Pass the raw password.
  $a->update('pass', $newPassword);
  $a->update('oneTimePass', '');

  // Mark the account as having signed the agreement + verified the email.
  // `agree` covers the Common Good Agreement acceptance; `verifyemail` covers
  // the one-time code the member just proved they received (same step
  // partnersignup.inc marks when its email code checks out).
  $a->update('signed, signedBy', now(), $a->fullName);
  $a->stepDone('agree');
  $a->stepDone('verifyemail');

  // Company first: the company the visitor described before opening this account is made now, with this person as its manager.
  // The session then acts for it, so its setup steps come next; after its last step the person's own steps follow (see goNextStep).
  $coA = NULL;
  if ($coInfo = $a->signupCo and $form = nni($coInfo, 'form') and $info = u\decryRay($form)) {
    include_once R_ROOT . '/forms/signupco.inc';
    if ($coA = makeCo($a, $info)) $coA->stepDone('signup');
    $a->update('signupCo', just('company companyPhone', $coInfo));
  }

  // Create a session for the member - same pattern as cgpaysso.inc.
  if (!drupal_session_started()) drupal_session_start();
  global $user;
  $user = (object) ['uid' => $uid];
  $_SESSION[SVAR_HEADER . 'myid']    = serialize($coA ? $coA->id : $uid);
  $_SESSION[SVAR_HEADER . 'agentId'] = serialize($uid);
  $cookieVal = session_id();

  // Create a device box row + cookie so downstream features see the device.
  $boxName  = 'box-' . $a->mainQid;
  $boxValue = u\code();
  $boxnum   = (db\get('MAX(boxnum)', 'r_boxes', ['uid' => $uid]) ?: 0) + 1;
  db\insert('r_boxes', [
    'uid'     => $uid,
    'code'    => $boxValue,
    'boxnum'  => $boxnum,
    'created' => now(),
    'access'  => now(),
    'channel' => TX_WEB,
  ]);

  $menu = ['Dashboard', 'History', 'Community'];
  if ($a->co) $menu[] = 'Company';
  if ($a->can(B_ADMIN)) $menu[] = 'Admin';
  $menu[] = 'Settings';

  return exitJson([
    'cookieName'     => session_name(),
    'sid'            => $cookieVal,
    'ssid'           => $cookieVal,
    'menu'           => $menu,
    'boxCookieName'  => $boxName,
    'boxCookieValue' => $boxValue,
    'uid'            => $uid,
    'qid'            => $a->mainQid,
    'next'           => ($coA ?: $a)->nextStepUrl(), // the first step left (a member-site path), or '' when none is left
  ], X_OK);
}
