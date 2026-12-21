<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

/**
 * Ask new member to verify their identity. Where the node app is configured, it has this page (an admin rechecking an SSN stays here).
 */
function formVerifyId($form, &$sta, $args = '') {
  global $mya;
  if (!$mya->admRecheckSsn and $url = w\nodeUrl()) return w\go("$url/settings/verifyid");
  
  if ($mya->stepIsDone('ssn') and $mya->nextStep() != 'verifyid' and !$mya->admRecheckSsn) return w\goNextStep(''); // don't allow DIY redo after SSN is verified
  extract(just('setMethod', $args, 0));

  if (u\isMobile()) js('x/jquery.finger.min');
  jsx('verifyid', 'method usa', $setMethod, $mya->usa);
  $title = t('Identity Verification');
  $subtext = t('As a registered Money Services Business, we are required by law to verify your identity. Fortunately, we have <%aSecure>top notch security</a>.', '_aSecure', atag(r\promoLink('about-us/privacy-and-security')));
  $legalName = textFld(t('Your Legal Name:'), [t('Legal name'), t('If your legal name is different (or longer), correct it here.')], dft($mya->fullName));
  $methodChoices = ray(t('|<b>Immediate and automatic</b> &mdash; Type your social security number and birth date.|Upload driver\'s license (to be verified by an administrator).|Upload government-issued photo ID (to be verified by an administrator).'));
  $method = radiosFld(REQ, '', dft(0), $methodChoices);  
  $idtype = textFld(t('ID Type:'), [t('Type of ID')]);
  $file = fileFld(t('ID File:'), t('Take a photo of your ID and upload it here (or email it us at %CGF_EMAIL).'));
  $suffix = []; // was suffix(lnk('', t('Show other options')))
  $federalId = ssnFld(FALSE, $suffix);
  $dob = dobFld(FALSE);
  $submit = t('Submit');

  $form = compact(ray('title subtext method idtype file legalName federalId dob submit'));
  return cgform($form);
}

function formVerifyId_validate($form, &$sta) {
  global $mya;
  extract(just('method idtype legalName', $sta['input']));

  if (!is_dir(PHOTOID_DIR)) mkdir(PHOTOID_DIR, 0755) or u\FAIL('cannot create photo ID directory'); // required for tests

  if ($legalName != $mya->fullName and r\isCriminal($legalName, FALSE)) {
    r\tellAdmin(t('Legal name flagged as criminal'), $sta['input']);
    return softErr(t('There is a problem with your account application. Please contact our support staff at %CGF_PHONE.'));
  }

  $ssnMethod = ($method == 0); // user chose SSN verification
  $checkFlds = $ssnMethod ? 'federalId dob' : 'dob';
  if (!formBasic_validate($form, $sta, $checkFlds)) return w\go('/settings/verifyid/setMethod=' . $method);
  if ($ssnMethod) return;
  
  // not SSN verification, so handle uploaded file
  $path = PHOTOID_DIR . "/$mya->mainQid";
  $fileData = uploadFile($path, NULL);
  if (!is_array($fileData)) return err($fileData . t(' Maybe try emailing it?'), 'file');
  $sta['filedata'] = $fileData + compact('idtype'); // in the form state, not the input, so only an upload can set it
  u\cryFile($path);
}
  
function formVerifyId_submit($form, &$sta) {
  global $mya;
  extract(just('legalName dob federalId', $sta['input'], NULL));
  $filedata = nni($sta, 'filedata');

  $mya->update('legalName dob yob', $legalName ?: $mya->fullName, $dob, date('Y', $dob)); // must precede ->verifySsn...

  if (nn($filedata)) {
    r\tellAdmin('id to verify', $filedata);
  } else {
    $mya->update(compact('federalId'));
    r\tinQueue($mya, $federalId, $legalName ?: $mya->fullName);
  }

  say(t('info saved'));

  return (!nn($filedata) and $mya->stepCount() > 1) ? w\skipStep('ssn', 'verifyid') : w\goNextStep('verifyid');
}