<?php
namespace CG\Web;
use CG as r;

require_once __DIR__ . '/token.inc';

/**
 * /cgpay/tell: let the node app tell the staff something (the same notice r\tellAdmin sends).
 *   body: {to: admin, message, topic, uid}: message is the text (up to 200 characters), topic the subject keyword, uid the member it is about.
 *   200 {sent: 1}; 400 for anything else
 */
function cgpayTell() {
  if (($in = appIn()) === FALSE) return;
  extract(just('to message topic uid', $in, ''));
  if ($to !== 'admin' or !is_string($message) or $message === '' or mb_strlen($message) > 200 or !is_string($topic) or !preg_match('/^[A-Za-z0-9 ]{1,40}$/', $topic)) return exitJust(X_SYNTAX);
  $subs = compact('topic');
  if ((int) $uid and r\acct((int) $uid)) $subs['uid'] = (int) $uid;
  r\tellAdmin($message, $subs);
  return exitJson(['sent' => 1], X_OK);
}
