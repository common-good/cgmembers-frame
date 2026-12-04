<?php
namespace CG\Web;
use CG as r;

require_once __DIR__ . '/token.inc';

const TELLS_PER_HOUR = 5; // per member (or for none), so not even a caller with the shared secret can flood the staff's inbox

/**
 * /cgpay/tell: let the node app tell the staff something (the same notice r\tellAdmin sends).
 *   body: {to: admin, message, topic, uid}: message is the text (up to 200 characters), topic the subject keyword, uid the member it is about.
 *   200 {sent: 1}; 429 {error: flooding} after TELLS_PER_HOUR notices about the same member in an hour; 400 for anything else
 */
function cgpayTell() {
  if (($in = appIn()) === FALSE) return;
  extract(just('to message topic uid', $in, ''));
  if ($to !== 'admin' or !is_string($message) or $message === '' or mb_strlen($message) > 200 or !is_string($topic) or !preg_match('/^[A-Za-z0-9 ]{1,40}$/', $topic)) return exitJust(X_SYNTAX);
  $subs = compact('topic');
  if ((int) $uid and r\acct((int) $uid)) $subs['uid'] = (int) $uid;
  $who = nni($subs, 'uid') ?: 'none';
  if (!\flood_is_allowed('cgpay_tell', TELLS_PER_HOUR, HOUR_SECS, $who)) return appErr('flooding', X_TOOMANY);
  \flood_register_event('cgpay_tell', HOUR_SECS, $who);
  r\tellAdmin($message, $subs);
  return exitJson(['sent' => 1], X_OK);
}
