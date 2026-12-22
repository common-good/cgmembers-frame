<?php
namespace CG\Web;
use CG as r;
use CG\Db as db;
use CG\Util as u;

include_once __DIR__ . '/../signup.inc'; // jointSignup

/**
 * @file
 * Server-to-server signup endpoint for the SvelteKit cgpay app.
 *
 * The cgpay /signup page POSTs here through its /api/signup proxy. This
 * endpoint:
 *   1. verifies the shared secret
 *   2. validates the body (reusing the same checks the legacy PHP /signup form uses)
 *   3. creates a new Acct in the "unverified" state (no `signed` bit yet)
 *   4. generates a one-time verification code + emails it to the member
 *   5. returns {uid, qid, status: 'verify_email'}
 *
 * Verification + password-set happen on the companion /cgpay/signup-verify
 * endpoint. The SSO cookie is NOT set here - the account cannot act until it
 * is verified.
 *
 * Shared secret: config.json `cgpaySsoSecret` -> CGPAY_SSO_SECRET.
 */
function cgpaySignup() {
  global $channel; $channel = TX_API;

  if (nni($_SERVER, 'REQUEST_METHOD') !== 'POST') return exitJust(X_SYNTAX);

  $expected = CGPAY_SSO_SECRET;
  $provided = nni($_SERVER, 'HTTP_X_CG_INTERNAL_TOKEN');
  if (empty($expected) || empty($provided) || !hash_equals($expected, $provided)) {
    return exitJust(X_UNAUTH);
  }

  $body = json_decode(test() ? nni($GLOBALS, 'testBody') : file_get_contents('php://input'), TRUE);
  if (!is_array($body)) return exitJust(X_SYNTAX);

  $fullName     = trim((string) nni($body, 'fullName'));
  $email        = trim((string) nni($body, 'email'));
  $phone        = trim((string) nni($body, 'phone'));
  $zip          = trim((string) nni($body, 'zip'));
  $country      = (int) (nni($body, 'country') ?: US_COUNTRY_ID);
  $accepted     = (bool) nni($body, 'agreementAccepted');
  $captchaToken = trim((string) nni($body, 'captchaToken'));

  // optional carry-through fields - preserve acquisition + inviter attribution
  $invitationCode = trim((string) nni($body, 'invitationCode'));
  $source         = trim((string) nni($body, 'source'));
  // The node proxy reads $_COOKIE['ad'] (set when the visitor arrived from a
  // cg4.us/a=XXX / w=XXX / q=XXX QR or link) and forwards it as source2 so the
  // new signup path carries the same attribution the legacy /signup form picks
  // up itself.
  $source2        = trim((string) nni($body, 'source2'));
  $jointTo        = (int) nni($body, 'jid'); // the signed-in member opening a joint account with this new person (node takes it from the session)
  $co             = trim((string) nni($body, 'co')); // company first: the company form's answers (encrypted by formSignupCo_submit), kept until the account exists

  // Verify the captcha before touching the database. Fails closed on anything
  // but a Cloudflare-approved token: a missing/rejected token, OR a missing
  // TURNSTILE_SECRET in a non-dev environment (prod/staging without the secret
  // set would otherwise silently have no captcha at all). Dev envs still fall
  // open when the secret is empty so local setup without a Cloudflare account
  // can run the full signup path.
  if (TURNSTILE_SECRET === '') {
    if (!isDEV) {
      \watchdog('cgpay-signup', 'TURNSTILE_SECRET is not set in a non-dev environment; refusing signup to avoid an unguarded endpoint.', [], WATCHDOG_CRITICAL);
      return exitJson(['errors' => ['captcha' => t('Captcha check is misconfigured on the server. Please contact support.')]], X_FORBIDDEN);
    }
  } elseif (!(isDEV and test())) { // the feature tests have no token, whatever this machine's config says
    if ($captchaToken === '') return exitJson(['errors' => ['captcha' => t('Captcha check failed. Please reload the page and try again.')]], X_SYNTAX);
    if (!verifyTurnstile($captchaToken, nni($_SERVER, 'REMOTE_ADDR'))) {
      return exitJson(['errors' => ['captcha' => t('Captcha check failed. Please reload the page and try again.')]], X_SYNTAX);
    }
  }

  $errors = [];

  if ($fullName === '') {
    $errors['fullName'] = t('Please enter your full name.');
  } elseif ($err = u\badName($fullName)) {
    $errors['fullName'] = tr($err, ['field' => t('Name')]);
  } elseif (r\isCriminal($fullName, FALSE)) {
    // flagged name: tell admin, soft-fail with the FLN support code (mirrors legacy flow)
    r\tellAdmin(t('New potential member flagged as criminal'), $body);
    return exitJson(['errors' => ['fullName' => tr('code FLN')]], X_SYNTAX);
  }

  if ($phone === '') {
    $errors['phone'] = t('Please enter your phone number.');
  } elseif ($err = u\badPhone($phone, $country)) {
    $errors['phone'] = tr($err);
  }

  if ($email === '') {
    $errors['email'] = t('Please enter your email address.');
  } elseif (!emailOkay($email, TRUE, FALSE, TRUE)) { // format only (it also lowercases $email)
    $errors['email'] = tr('bad email');
  } elseif (emailDup($email, 0, TRUE)) {
    $errors['email'] = t('That email address is already in use. Sign in, or reset your password if you forgot it.');
  } elseif (emailDupCo($email)) {
    $errors['email'] = t('That email is already registered to a company account.');
  }

  if ($zip === '') {
    $errors['zip'] = t('Please enter your ZIP code.');
  } elseif ($err = u\badZip($zip, $country)) {
    $errors['zip'] = tr($err);
  }

  if ($jointTo and (!$m = r\acct($jointTo) or $m->co or $m->jid)) $errors['form'] = t('Only a personal account not joined yet can have a joint account.');
  if ($errors) return exitJson(['errors' => $errors], X_SYNTAX);

  $fullName = u\normalizeCase($fullName);
  list ($city, $state, $latitude, $longitude) = r\zipCity($zip);

  // source2 holds the full space-separated list of sources the visitor
  // accumulated before signing up (cg4.us appends to the `ad` cookie for any
  // non-member rather than overwriting, so we see the whole path - e.g.
  // "cge brochure26 card NEWABE" - not just the last touch). cg4.us has three
  // URL types that feed this cookie: a= go-to-app, w= go-to-website, q=
  // company account ID. It goes in the `source` field as it is, or before
  // what the visitor typed in "Referred by" when there is both.
  if ($source2 !== '') $source = $source === '' ? $source2 : mb_strtoupper($source2) . "-$source";

  $info = compact(ray('fullName email phone country zip city state'));
  if ($source !== '') $info['source'] = $source;
  if ($invitationCode !== '' and invitation($invitationCode, '', $inviter, $iCode) and $inviter) $info += ['helper' => $inviter, 'iCode' => $iCode, 'flags' => $iCode == IBY_FORM ? u\bit(B_CONFIRMED) : 0]; // as formSignup does: only an invitation by form is confirmed in advance

  if ($jointTo) {
    $a = r\acct(jointSignup($m));
    $a->update(['legalName' => $fullName, 'name' => r\uniqueName($fullName, $info), 'phone' => u\fmtPhone($phone, '+n')] + $info);
  } else $a = new r\Acct($info);
  if (!$a) return exitJust(X_SYNTAX);
  $uid = (int) $a->id;

  if ($co and $coInfo = u\decryRay($co) and $coName = nni($coInfo, 'fullName')) $a->update('signupCo', ['company' => $coName, 'companyPhone' => nni($coInfo, 'phone'), 'form' => $co]);

  // what the legacy form marks
  $a->setRisk('rents');
  $a->stepDone('signup');
  if ($accepted) $a->stepDone('agree'); // the older signup page asks for the Agreement here; the newer one asks at signup-verify

  // Food Fund promo marker: 'food' anywhere in the space-separated source2 list
  // means the visitor came through the Food Fund promo at some point before
  // signing up. Legacy /signup only looked at exact-match (signup.inc:154),
  // but with the accumulate-all cookie model the token can sit alongside others
  // like "cge food NEWABC" or (once cg4.us ships typed tokens) "a:cge w:food q:NEWABE".
  // Strip the optional a:/w:/q: prefix before the compare so either shape matches.
  if ($source2 !== '') {
    $tokens = array_map(function ($t) { return preg_replace('/^[awq]:/', '', $t); }, explode(' ', $source2));
    if (in_array('food', $tokens, TRUE)) $a->stepDone('food', FALSE);
  }

  if (nn($iCode, 0) < 0) invitation($invitationCode, $uid); // the first call only read the invitation; this one marks it used
  db\q('UPDATE r_invites SET invitee=:myid WHERE email=:email', ['myid' => $uid, 'email' => u\cry('P', $email)]);

  tellStaffNewMember($info + ['acctType' => CO_PERSONAL, 'qid' => $a->mainQid, 'name' => $a->name]);

  // Generate + email the verification code. Reuses `oneTimePass` which already
  // handles expiry; the cgpay/signup-verify endpoint checks against the same
  // field. Not the final password - member sets that on the verify step.
  // The `verify-cgpay` template links at CGPAY_URL/signup/verify (the node app)
  // and carries both qid and code in the URL so the member can finish the flow
  // in a new tab or on a different device.
  $code = $a->oneTimePass();
  $a->tell('verify-cgpay', ['name' => $a->name, 'qid' => $a->mainQid, 'code' => $code, 'cgpayUrl' => CGPAY_URL]);

  return exitJson([
    'uid'    => $uid,
    'qid'    => $a->mainQid,
    'status' => 'verify_email',
  ], X_OK);
}

/**
 * Verify a Cloudflare Turnstile token against siteverify. Returns TRUE on success,
 * FALSE on any failure (network, parse, or Turnstile rejecting the token).
 *
 * See https://developers.cloudflare.com/turnstile/get-started/server-side-validation/
 */
function verifyTurnstile($token, $remoteIp) {
  $url = 'https://challenges.cloudflare.com/turnstile/v0/siteverify';
  $post = http_build_query(array_filter([
    'secret'   => TURNSTILE_SECRET,
    'response' => $token,
    'remoteip' => $remoteIp ?: NULL,
  ]));

  $ctx = stream_context_create(['http' => [
    'method'  => 'POST',
    'header'  => "Content-Type: application/x-www-form-urlencoded\r\n",
    'content' => $post,
    'timeout' => 5,
    'ignore_errors' => TRUE,
  ]]);
  $raw = @file_get_contents($url, FALSE, $ctx);
  if ($raw === FALSE) return FALSE;

  $data = json_decode($raw, TRUE);
  return is_array($data) && !empty($data['success']);
}
