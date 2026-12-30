<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

include_once __DIR__ . '/changepassword.inc';
include_once __DIR__ . '/pass.inc';

/**
 * Send the new member a link and a code, to verify their email address.
 */
function formVerifyEmail($form, &$sta, $args = '') {
  global $mya;

  extract(just('qid code verify', $args, NULL));
  if (!$verify) { // send link to verify email
    if (!$mya or !$mya->can(B_MANAGE)) return softErr(t('You are no longer signed in.'));
    if (emailCheckLeft($mya) and $url = w\nodeUrl()) return w\go("$url/settings/verifyemail");
    $title = t('Verify Your Email Address');
    $subtext = t('sent email', 'email', $mya->email) . t('<p><%a>Resend or change email</a></p>', '_a', atag('/settings/resend'));
    return cgform(compact(ray('title subtext')));
  }

  if (!$a = r\acct($qid)) return hack(t('Tried to verify nonexistent account: ' . $args));
  
  if (!$mya or $mya->id != $a->id or $mya->agentId != $a->agentId) { // not signed in to the right account, so sign in
    $mya = NULL; // for companies, this flags that we're not signed in right
    w\signout(TRUE); // close the wrong old account, if any
    if (flooding(r\loginString($qid), $sta, $err)) return w\softErr($err); // handle getting hammered
    if (!$a->passwordOkay(nn($code), 'pass', $err)) return w\softErr($err); // check oneTimePass
    noFlood($sta);
    if ($a->co) {
      $url = $a->nextStepUrl('verifyemail', $msg); // not stepDone() first: nextStepUrl would no longer see that this was the last step, so would not activate
      say('verified email');
      say($msg);
      if ($a->ok) {
        return go('empty'); // just say the message if done with signup (no need to sign back in)
      } else {
        if ($url) say(tr('continue co setup')); // otherwise only the agent's own account is holding up approval
        return go('signin?name=' . $a->agentA->mainQid); // showing agent account ID is okay (secure) because the code matched
      }
    }
  } elseif ($a->co) {
    say('verified email');
    return goNextStep('verifyemail'); 
  } // Nothing useful on verify page for companies

  $a->nextStepUrl('verifyemail'); // this step is unique in that it is completed simply by visiting the page
  
  $title = t('Verified!');
  $subtext = tr('verified email') . tr('pass advice');
  $submit = submit($a->stepCount() > 1 ? t('Next') : t('Finish')); // can't use setupFoot() here because not signed in
  
  $uid = hidFlds(['uid' => $a->id]);
  $verify = hidFld($verify);

  return cgform(compact(ray('title subtext uid verify')) + w\pickPassword(FALSE) + compact('submit'));
}

function formVerifyEmail_validate($form, &$sta) {if (nni($sta['input'], 'showPass')) return formChangePassword_validate($form, $sta);}

function formVerifyEmail_submit($form, &$sta) {
  global $mya;
  extract(just('pw', $sta['input'], NULL));
  if (!$uid = nni(hidFlds($sta, 'uid'), 'uid')) return w\badPage();

  $mya = r\setAcct($uid, $sta);

  $mya->update('oneTimePass', '');
  if ($pw) {
    say('pass saved');
    $mya->update('pass', $pw);
  }

  if (!$mya->stepCount()) say($mya->signupDone()); // special case because step was completed just by visiting this page
  return w\goNextStep('verifyemail');
}
