<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/token.inc';

/**
 * /cgpay/step-done: the node app saved the last step left; finish the task as the step-done page does (goStepDone),
 * activating the account when it qualifies (with its email and first bank transfer). Only a step already done counts.
 *   body: {uid, step}
 *   200 {url, message}: url is the PHP path of a step still left ('' if none), message the text to show the member ('' if none)
 *   400 for a bad uid or step
 */
function cgpayStepDone() {
  if (($in = appIn()) === FALSE) return;
  extract(just('uid step', $in, ''));
  if (!is_string($step) or !isset(r\allSteps()[$step]) or !(int) $uid or !$a = r\acct((int) $uid)) return exitJust(X_SYNTAX);
  $url = $a->nextStepUrl($a->stepIsDone($step) ? $step : '', $msg);
  $message = $msg ? trim(preg_replace('/\s+/', ' ', strip_tags(str_replace('</', ' </', tr($msg))))) : '';
  return exitJson(compact('url', 'message'), X_OK);
}
