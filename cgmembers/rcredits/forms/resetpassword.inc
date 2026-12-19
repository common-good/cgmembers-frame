<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/changepassword.inc';
include_once __DIR__ . '/signin.inc';


/**
 * Reset password by choosing a new one from an official email link.
 */
function formResetPassword($form, &$sta, $args = '') {
  global $mya; // not yet saved in session
 
  extract(just('qid code', $args, NULL));
  if (!$qid or !$code) return softErr('invalid link');
  
  $a = r\acct($qid);
    
  w\signout(TRUE); // close the wrong old account, if any
  if (flooding($uid = r\loginString(nn($qid)), $sta, $err)) return w\softErr($err); // handle getting hammered
  if (!$mya = $a ?: r\acct($uid)) return w\softErr(t('That is not a recognized account ID and one-time password.'));
  if (!$mya->passwordOkay(nn($code), 'pass', $err)) return w\softErr($err);
  noFlood($sta);
  
  $title = t('Choose a New Password');
  $subtext = tr('pass advice');
  $passFlds = w\pickPassword(TRUE, REQ);
  $submit = t('Submit');
  
  $uid = hidFlds(['uid' => $mya->id]);

  return cgform(compact(ray('title subtext uid')) + $passFlds + compact('submit'));
}

function formResetPassword_validate($form, &$sta) {return formChangePassword_validate($form, $sta);}

function formResetPassword_submit($form, &$sta) {
  global $mya;
  extract(just('pw', $sta['input']));
  if (!$uid = nni(hidFlds($sta, 'uid'), 'uid')) return w\softErr(t('There was a problem with that page request.'));

  $mya = r\setAcct($uid, $sta);

  $mya->update('oneTimePass', '');
  if ($pw) {
    say('pass saved');
    $mya->update('pass', $pw);
    endOtherSessions($mya->id);
  }

  return w\go($mya->admin ? 'sadmin/followup' : 'dashboard');
}
