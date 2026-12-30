<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/token.inc';
include_once __DIR__ . '/tx.inc';
include_once R_ROOT . '/forms/pass.inc';

/**
 * /cgpay/verify-email: node's email check step sends the link again, to a corrected address if the member gives one, as
 * PHP's resend page does. Only while the step is left: later, the address changes on the contact page.
 *   body: {ssid, email}
 *   200 {email}: where it went
 *   400 {errors: {field: message}}
 */
function cgpayVerifyEmail() {
  global $mya;
  if (($in = appIn()) === FALSE or !appWho($in)) return;
  if (!$mya->can(B_MANAGE) or !emailCheckLeft($mya)) return exitJson(['errors' => ['form' => t('There is no email check left to do for this account.')]], X_SYNTAX);
  $email = trim((string) nni($in, 'email'));
  if (!emailOkay($email, TRUE, NULL, TRUE)) return exitJson(['errors' => ['email' => tr('bad email')]], X_SYNTAX);
  if (!$mya->co and emailDup($email, $mya->id, TRUE)) return exitJson(['errors' => ['email' => t('Someone is already using that email address (maybe you!).')]], X_SYNTAX);

  if ($email != $mya->email) $mya->update('email', $email);
  tellVerify($mya);
  return exitJson(compact('email'), X_OK);
}
