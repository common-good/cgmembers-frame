<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/tx.inc'; // appWho
require_once R_ROOT . '/forms/signupco.inc';

/**
 * /cgpay/signup-co: node's company form, checked and carried out as PHP's own form is (formSignupCo).
 *   body: the form's answers (SIGNUPCO_FLDS, sellCG, code: an invitation), agreementAccepted, and for a signed-in member ssid (see appWho)
 *   signed in: makes the company, managed by the member (or by the member an administrator is helping), and replies 200 {url}: the PHP path that
 *     makes the session act for the company and goes on to its first step
 *   a visitor: replies 200 {co, coName}: the answers sealed for node's signup page. The company is made once the person's account exists (cgpaySignupVerify).
 *   400 {errors: {field: message}} for bad answers (field "form": the application as a whole)
 */
function cgpaySignupCo() {
  global $mya;
  if (($in = appIn()) === FALSE) return;
  if ($signedIn = nni($in, 'ssid') and !appWho($in)) return;

  $info = array_map(fn($v) => trim((string) $v), array_filter(just(SIGNUPCO_FLDS . ' sellCG code', $in, ''), 'is_scalar'));
  $errors = [];
  foreach (ray('fullName email phone zip selling federalId founded') as $k) if (nni($info, $k, '') === '') $errors[$k] = t('This is required.');
  if (!(int) nni($info, 'coType') or !isset(ray(CO_TYPES)[(int) $info['coType']])) $errors['coType'] = t('Choose the type of company.');
  if (!nni($in, 'agreementAccepted')) $errors['agreementAccepted'] = t('You must agree to the Common Good Agreement to continue.');
  $helping = ($signedIn and $mya->admin and !$mya->co and $mya->id != $mya->agentId); // an administrator opening a company account for a member
  if ($helping and !$mya->admHelpSignup) $errors['form'] = t('You cannot open an account for this member.');
  if (!$errors and $bad = coBad($info)) $errors[$bad[1] ?: 'form'] = tr($bad[0], ['field' => $bad[1]]);
  if ($errors) return exitJson(compact('errors'), X_SYNTAX);

  if (!$signedIn) return exitJson(['co' => u\cryRay($info), 'coName' => $info['fullName']], X_OK);

  if (!$coA = makeCo($helping ? $mya : $mya->agentA, $info)) return exitJust(X_SYNTAX);
  $coA->stepDone('signup');
  return exitJson(['url' => "change-account/acct=$coA->mainQid&page=" . u\urlify($coA->nextStepUrl())], X_OK);
}
