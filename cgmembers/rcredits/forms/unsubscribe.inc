<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

define('UNSUBSCRIBE_REASONS', t('moved:I have moved or am moving., clueless:I don\'t get the point of it. <i>You might want to see our short <b>%vid</b>. It\'s actually pretty amazing.</i>, desert:There are not enough participating businesses in my area., scared:I don\'t trust it., frustrated:It\'s too hard to use., other:Other'));

/**
 * Send an email to Common Good
 */
function formUnsubscribe($form, &$sta, $args = '') {
  extract(just('code qid', $args, ''));

  if (!u\crypted('P', $code) or !$qid or !$a = r\acct($qid) or u\decry('P', $code) !== $a->email) { // a link for another account shows nothing of this one
    $title = t('Unsubscribe');
    $subtext = t('<p>To close your %PROJECT account, please click the "Unsubscribe" link at the bottom of any email from us. 
      Or send us a message by email or use our <%a>Contact form</a> to say "close my account" (be sure to include your account ID).</p>
      <p>Once we have received your request (and confirmed by email, if you use the Contact form), we will delete all your data to the extent permitted by law.</p>
      <p>If you have used your account actively, we will instead deactivate your account, archive it (highly encrypted), 
      wait at least 5 years (as required by law), then delete all personally identifying information.</p>',
      '_a', atag(r\promoLink('about-us/contact-us')));
    return cgform(compact(ray('title subtext')));
//    return softErr(t('That is not a valid Unsubscribe link.'));
  }
    
  db\q('UPDATE r_invites SET nonudge=:NOW WHERE email=:code', compact('code'));
  if ($a->balance < 0) return softErr(t('You have a negative balance of $%amt. You will need to add funds before closing your %PROJECT account.', 'amt', u\fmtAmt($a->balance)));
  if (db\exists('tx_requests', 'payer=:id AND status=:TX_APPROVED', ray('id', $a->id))) return softErr(t('You have approved one or more payments that you have not yet actually paid. You will need to pay or cancel those before closing your %PROJECT account. Sign in at :CG_DOMAIN and click History, then Pending Payments.'));
  
  $msg = t('<p>Your request to unsubscribe is received.</p>');  
  
  if ($qid) {
    $title = t('Unsubscribe');
    $subtext = $msg . t('<p>If you would, please tell us why you are unsubscribing, so we can try to improve.</p>');
    $why = ray(UNSUBSCRIBE_REASONS);
    $why['clueless'] = tr($why['clueless'], '_vid', lnk(VIDEO_URL, t('video')));
    $why = boxesFld(t('Reason:'), '', '', $why);
    $comments = areaFld(t('Comments:'));
    $submit = t('Unsubscribe');
    return cgform(compact(ray('title subtext why comments submit')));
  } else { say($msg); }
}

function formUnsubscribe_validate($form, &$sta) {
  extract(just('why', $sta['input'], NULL));
  if (!$why) return say(t('You must choose at least one reason.'), 'why');
}

function formUnsubscribe_submit($form, &$sta) {
  global $mya;
  
  extract($info = just('why comments', $sta['input'], NULL));
  extract(just('code qid', nni($sta['build_info']['args'], 0, ''), '')); // the signed link names the account, not the posted fields
  $info += compact('qid') + ['email' => $email = u\crypted('P', $code) ? u\decry('P', $code) : ''];

  if ($why) {
    $whys = ray(UNSUBSCRIBE_REASONS);
    foreach ($why as $i => $k) $why[$i] = $whys[$k];
    $info['why'] = $why = join(', ', $why);
  }
  
  $msgs[] = 'thank tell';
  $a = r\acct($qid);
  $topic = tr('%nm unsubscribed (%qid)', 'nm qid', $a ? $a->fullName : '', $qid);
  if (!$a or $email === '' or $email !== $a->email) {
    $info['fishy'] = t('Might be a hack; email disagrees with account.');
    r\tellCAdmin($topic, $info, $a ? $a->id : NULL);
    return go('empty', join('|', $msgs));
  }

  if ($mya and in($a->id, [$mya->id, $mya->agentId]) and $a->closeOutcome()[0] == 'delete') signout(TRUE); // don't leave user with a deleted account open
  $out = $a->close("$why: $comments", '', [$topic, $info]);
  if ($out == 'deleted') $msgs[] = 'acct deleted|return welcome';
  if ($out == 'closed') $msgs[] = 'now closed|return welcome';
  return go('empty', join('|', $msgs));
}
