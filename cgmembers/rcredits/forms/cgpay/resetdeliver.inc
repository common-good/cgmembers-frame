<?php
namespace CG\Web;
use CG as r;
use CG\Util as u;

require_once __DIR__ . '/sendcode.inc';

/**
 * @file
 * Server-to-server: deliver a password reset code. The older name of /cgpay/send-code with purpose reset; it goes away
 * once node calls send-code everywhere.
 *   POST {uid, channel: email|sms, code} with X-CG-Internal-Token; replies as /cgpay/send-code.
 */
function cgpayResetDeliver() {
  if (($in = appIn()) === FALSE) return;
  return sendCode((int) nni($in, 'uid'), (string) nni($in, 'code'), 'reset', nni($in, 'channel'));
}
