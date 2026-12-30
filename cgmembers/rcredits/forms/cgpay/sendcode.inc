<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Db as db;
use CG\Util as u;

require_once __DIR__ . '/token.inc';

/**
 * @file
 * Server-to-server: send a code that the node app made and stored (hashed): a password reset code or a sign-in passcode.
 *
 * POST {uid, code, purpose: reset | signin, channel: email | sms} with X-CG-Internal-Token. Node owns the codes and their
 * limits; this only sends the message, with a daily cap per account and purpose in case a caller skips those limits.
 * Replies {channel} naming the channel actually used, or {channel: null} when nothing was sent (no such account, a
 * company-only account, or the send failed). A text that cannot be sent falls back to email; a passcode goes by email only.
 */
const RESET_DELIVERS_PER_DAY = 12; // a little above node's own limit (MAX_PER_DAY in cgpay's reset.ts), which normally decides
const SIGNIN_CODES_PER_DAY = 30; // node's flood control (10 wrong passwords in 6 hours) normally decides

function cgpaySendCode() {
  if (($in = appIn()) === FALSE) return;
  return sendCode((int) nni($in, 'uid'), (string) nni($in, 'code'), (string) nni($in, 'purpose'), (string) nni($in, 'channel'));
}

/**
 * Send the code and reply {channel}: see the file header. Also serves the older /cgpay/reset-deliver.
 */
function sendCode($uid, $code, $purpose, $by) {
  $reset = ($purpose == 'reset');
  if (!$uid or !in($purpose, 'reset signin') or !in($by, 'email sms') or !preg_match($reset ? '/^[0-9]{6}$/' : '/^[0-9]{8}$/', $code)) return exitJust(X_SYNTAX);
  u\loga('in', compact(ray('uid purpose by'))); // never log the code

  $a = r\acct($uid);
  $none = ['channel' => NULL];
  if (!$a or ($a->co and !$a->trialco)) return exitJson($none, X_OK); // same rule as the web forms: companies act through their managers
  $event = $reset ? 'cgpay_reset_deliver' : 'cgpay_send_signin';
  if (!\flood_is_allowed($event, $reset ? RESET_DELIVERS_PER_DAY : SIGNIN_CODES_PER_DAY, DAY_SECS, $uid)) return exitJson($none, X_OK);
  \flood_register_event($event, DAY_SECS, $uid);

  if (!$reset) return exitJson(r\rMail('confirm-signin', $uid, ['nonce' => $code]) ? ['channel' => 'email'] : $none, X_OK);
  if ($by == 'sms') {
    require_once R_ROOT . '/cg-sms.inc';
    if (r\smsResetCode($a, $code)) return exitJson(['channel' => 'sms'], X_OK);
  }
  return exitJson($a->tell('reset-code', compact('code')) ? ['channel' => 'email'] : $none, X_OK);
}
