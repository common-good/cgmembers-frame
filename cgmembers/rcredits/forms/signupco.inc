<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once R_ROOT . '/forms/signup.inc'; // for validation

const SIGNUPCO_FLDS = 'coType selling fullName legalName email phone federalId founded zip'; // the company form's answers that go in the account record

/**
 * Open a trial company account
 * Four cases:
 *   Signed in as an administrator, creating a company account for a member by clicking the button: do it.
 *   Signed in as an administrator otherwise: sign out and continue.
 *   Signed in as a member: create a related company account.
 *   Not signed in (company first): keep the answers and go on to open the person's own account on node's signup page.
 *     The company is made, with that person as its manager, once the person's account exists (see cgpaySignupVerify).
 */
function formSignupCo($form, &$sta, $args = '') {
  global $mya;
  global $signupArgs; // for testing
  
  extract(just('relate code', $args, FALSE));
  if ($url = w\nodeUrl()) return w\go("$url/signup-co" . ($code ? '?' . http_build_query(compact('code')) : '')); // the form is in node

  $title = t('Open a Company Account');
  if (!$mya and !CGPAY_URL) { // not signed in, and no node signup to send the visitor on to
    $subtext = t(<<< X
      <p>The first step is to open a personal account (even if you never use it) for signing in to your company account. To get started, <%aSignup>click here</a>.</p>
      <p><b>If you already have a personal account</b>, <%aSignin>click here</a> to sign in. Then click "Create a Company Account".</p>
      <p>This extra step is important for security &mdash; by law you can't open a financial account unless your identity has been verified.</p>
X
    , '_aSignin _aSignup', atag(first('/signin', '/signup-co/relate=1&' . $args)), atag('/signup/' . $args));
    return cgform(compact(ray('title subtext')));
  }

  $a = !$mya ? NULL : (($mya->admHelpSignup and $relate and !$mya->co) ? $mya : $mya->agentA); // admins open company accounts on behalf of others

  if ($a and $coInfo = $a->signupCo) {
    extract(just('company companyPhone', $coInfo, '')); // predict co name
    if (!findCompany($company, $companyPhone)) list ($fullName, $phone) = [$company, $companyPhone];
  }
  $agentQid = hidFld($a ? $a->mainQid : '');

  $subtext = t(<<< X
    <p>Opening a Common Good Company Account is very much like opening a personal account. We will guide you through several short steps.</p>
    <p>If you need help, please ask (our contact information is at the bottom of every page).</p>
X
  ) . ($a ? '' : t('<p>After this form you open your own personal account, for signing in to the company account. The company account is created as soon as yours is ready, with you as its manager.</p>'));
  
//  $forother = item(w\lnk('/signup/' . $args, t('open a personal account instead')));
  
  $args = hidFld($args);

  $coType = coTypeFld();
  
  extract(just('fullName email', w\nameAndEmailFlds(TRUE, nn($fullName), '')));

  $legalName = textFld(t('Legal Name:'), [t('Company legal name'), t('Type the full legal name of the company (if different).')]);
  $federalId = passFld(REQ . tr('einTitle'), [tr('einDesc')], autofill('off'));
  $founded = foundedFld($mya ? $mya->founded : '', REQ);

  $email['#help'][1] = preg_replace('/ \\(.*\\)/', '', $email['#help'][1]); // don't talk about settings
  $phone = textFld(t('Company Phone:'), [t('Company phone number')], required(nn($phone) ? u\fmtPhone($phone, '-') : ''));
  $zip = zipFld();

  $selling = textFld(t('Selling:'), [t('Products'),t('Enter a <b>VERY SHORT</b> transaction description (for example "food") for when you make a sale. This will appear in the description of the transaction for both you and the customer (for example "$20 for <i>food</i> on %dt")', 'dt', fmtDt(now()))], required($mya ? $mya->selling : '') + maxlen(SELLING_MAXLEN));
  $sellCG = boolFld(t('Sell Credit:'), t('Do you want to accept customer cash in exchange for your %PROJECT credit (recommended)?'), 1);

  $midtext = t('<h3>%PROJECT Agreement</h3><p>I commit this company to the terms of the <%a>%PROJECT Agreement</a>%same.</p>', '_a same', 'a id="show-agreement"', $a ? t(' (the same agreement I signed as an individual)') : '');
  extract(just('agreement details', formAgreement($form, $sta)));
  $submit = t('I agree'); // was t('Submit');
  jsx('signupco');
  
  return cgform(compact(ray('title subtext coType fullName legalName email zip phone selling sellCG founded federalId midtext agreement submit args agentQid')));
}
  
function formSignupCo_validate($form, &$sta) {
  if (!$bad = coBad($sta['input'])) return;
  return $bad[1] ? say($bad[0], ['field' => $bad[1]], $bad[1]) : softErr($bad[0]);
}

/**
 * Check a company form's answers and standardize them in place. Return FALSE if they are fine, else [what is wrong, the field ('' for the application as a whole)].
 */
function coBad(&$info) {
  extract(u\normalizeCase(just('fullName legalName', $info, NULL)));
  extract(just('zip phone email selling federalId founded', $info));

  foreach (ray('fullName legalName') as $field) if ($field != 'legalName' or $$field) {
    $$field = trim(str_replace('  ', ' ', u\normalizeCase(nn($$field))));
    if ($err = u\badName($$field)) return [$err, $field];
  }
  if (r\isCriminal($fullName, TRUE) or r\isCriminal($legalName, TRUE)) {
    r\tellAdmin(t('New potential member flagged as criminal'), $info);
    return [t('There is a problem with your account application. Please contact our support staff at %CGF_PHONE.'), ''];
  }

  if ($err = u\badEin($federalId, TRUE)) return [$err, 'federalId'];
  if ($err = u\badDob($founded, TRUE)) return [$err, 'founded'];

  if ($err = u\badZip($zip)) return [$err, 'zip'];
  if ($err = u\badPhone($phone)) return [$err, 'phone'];
  if (!emailOkay($email, TRUE, NULL, TRUE)) return ['bad email', 'email'];
  if ($err = zBadSelling($selling)) return [$err, 'selling'];
  
  u\preray(compact(ray('fullName legalName zip phone email selling federalId founded')), $info); // fix formatting and add name
  return FALSE;
}
  
function formSignupCo_submit($form, &$sta) {
  $dbFields = SIGNUPCO_FLDS;
  extract(just($dbFields . ' sellCG agentQid args', $sta['input'], NULL));
  extract(just('code', nn($args, []), NULL));
  $info = just($dbFields, $sta['input']) + compact(ray('sellCG code'));

  if (!$agentQid) { // a visitor: the person's own account comes next, then the company (see cgpaySignupVerify)
    signout(TRUE);
    return w\go(CGPAY_URL . '/signup#' . http_build_query(['co' => u\cryRay($info), 'coName' => $info['fullName']]));
  }

  signout(TRUE);
  $agentA = r\acct($agentQid);
  r\setAcct($agentA); // set agent
  if (!$newA = makeCo($agentA, $info, $sta)) return say('cannot create account', 'zot');
  return w\goNextStep('signup');
}

/**
 * Create a company account from the company form's answers ($info: SIGNUPCO_FLDS, sellCG and an invitation code), managed by $agentA,
 * and email the company a code to verify its email address. Returns the new account. If $sta is given, the form's session then acts for the company.
 * Used by the form (a signed-in member) and, for company-first signup, once the person's own account exists (cgpaySignupVerify).
 */
function makeCo($agentA, $info, &$sta = NULL) {
  extract(just(SIGNUPCO_FLDS . ' sellCG code', $info, NULL));
  $helper = $agentA->id;
  $legalName = $legalName ?: $fullName;

  list ($city, $state, $latitude, $longitude) = r\zipCity($zip);
  $flags = u\bit(B_CO) | u\bit(B_CONFIRMED);
  $info = []; foreach (ray(SIGNUPCO_FLDS . ' flags state helper') as $k) if (isset($$k)) $info[$k] = $$k;

  if (!$newA = new r\Acct($info)) return NULL;
  if ($sta) r\setAcct($newA->id, $sta);

  foreach (ray(CO_APP_DFTS) as $i) $newA->setCoBit(APP_CANS + $i);
  if ($sellCG) foreach ([CO_SELLCG, APP_CANS + CO_R4USD, APP_CANS + APP_CAN_BITS + CO_R4USD] as $k) $newA->setCoBit($k);

  list ($myid, $name, $qid) = [$newA->id, $newA->name, $newA->qid];
  tellStaffNewMember($info + compact(ray('qid name'))); // report to staff and user

  $newA->newRelation(ray('other otherNum owner permission', $agentA->id, 1, TRUE, r\perm(B_MANAGE)));
  if ($agentA->stepIsDone('verifyemail') and mb_strtolower($agentA->email) == mb_strtolower($newA->email)) {
    $newA->stepDone('verifyemail'); // the manager already proved this address is theirs
  } else {$newA->tell('verify-co', ray('qid code pwMsg', $qid, $newA->oneTimePass($name, TRUE), t('co nonpass')));}

  if ($code) w\invitation($code, $myid); // mark invitation used

  $newA->update('signed, signedBy', now(), $agentA->fullName);
  $newA->stepDone('agree');
  return $newA;
}
