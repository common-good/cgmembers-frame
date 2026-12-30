<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

/**
 * Ask new member to supply or confirm their SSN and/or birthdate (by typing it again). Possibly from an email link.
 * Where the node app is configured, it has this page for a signed-in member (an admin rechecking an SSN stays here).
 */
function formSsn($form, &$sta, $args = '') {
  $mya = w\eLinkAcct($sta, $args, 'acct');
  if (r\acct() and !$mya->admRecheckSsn and $url = w\nodeUrl()) return w\go("$url/settings/ssn");
  
  if ($mya->stepIsDone('ssn') and $mya->hasFid and !$mya->admRecheckSsn) return w\softErr(t('Your SSN has already been validated.')); // don't allow DIY redo after SSN is verified

  $federalId = ssnFld(REQ);
  $dob = dobFld(REQ);
  
  $ssnData = $mya->ssnData;
  $retry = (!empty($ssnData) or (isDEV and !$mya->member) or $mya->task == 'person');
  $legalName = NULL;
  
  if (irsNoMatch($mya)) { // the IRS could not match the name and SSN: the member corrects either
    $title = t('Correct Your Name or SSN');
    $subtext = t('The IRS could not match the name and social security number you gave us, which we need for your tax forms. Please type your legal name exactly as it appears on your Social Security card, and your social security number.');
    $legalName = textFld(REQ . t('Legal Name:'), [t('Legal name')], dft($mya->legalName ?: $mya->fullName));
    $dob = NULL;
  } elseif ($retry) {
    if ($badBday = (is_array($ssnData) and nni($ssnData, SSN_ERR_INDEX) == t('bad birthdate'))) {
      $thing = t('Birth Date');
      $federalId = NULL;
    } else {
      $thing = t('SSN');
      $dob = NULL;
    }
    $title = t('Confirm Your ') . $thing;
    $subtext = t('Our 3rd party service was unable to verify your %thing automatically. Please type it again (carefully) in case there was a typo.', 'thing', strtolower($thing));
  } else {
    $title = t('Verify Your Identity for the IRS');
    $subtext = t('As with any financial institution, we are required to report transactions to the IRS.');
  }

  $retrying = hidFld($retry);
  $submit = t('Submit');
  
  $form = compact(ray('title subtext legalName federalId dob retrying'));
  $form += $retry ? compact('submit') : setupFoot($submit, [], TRUE);
  return cgform($form);
}

function formSsn_validate($form, &$sta) {
  return formBasic_validate($form, $sta, 'federalId dob');
}

function formSsn_submit($form, &$sta) {
  extract(just('legalName federalId dob retrying', $sta['input']));
  $mya = w\eLinkAcct($sta);
  $irs = irsNoMatch($mya); // an IRS answer may serve only to get a correct SSN (26 USC 3406(f)), so it sets no risk

  foreach (ray('federalId dob') as $k) {
    if (isset($$k)) {
      if (!empty($mya->$k) and !$irs) {
        if ($same = ($mya->$k == $$k)) $mya->setRisk($k == 'dob' ? 'dobOff' : 'ssnOff');
      }
      $mya->update(compact($k));
    }
  }
  if (isset($legalName)) $mya->update('legalName', trim($legalName));
  if (isset($federalId)) r\tinQueue($mya, $federalId, $mya->legalName ?: $mya->fullName);
 
  if (!r\acct()) return doSay(t('info saved|setup complete')); // r\acct not $mya!
  if ($mya->stepCount() > 1 and !$retrying) {
    say('info saved|step completed');
    return w\skipStep();
  } else return w\goNextStep('ssn');
//  return ($mya->stepCount() > 1 and !$retrying) ? w\skipStep() : w\goNextStep('ssn');
}

/**
 * Say whether the IRS's TIN Matching last said the member's name and SSN do not match (or the SSN is bad or not issued).
 */
function irsNoMatch($a) {
  $irs = is_array($d = $a->ssnData) ? nni($d, 'irs') : NULL;
  return is_array($irs) and in((int) nni($irs, 'code'), [1, 2, 3, 7]);
}
