<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

/**
 * Get a transaction request (usually pay or charge) and process it
 * @param string $args: all or some parameters for the form (when called from directory or draft form)
 */
function formTx($form, &$sta, $type, $args = '') {
  extract(just('who amount goods purpose nonmember', $args, ''));
  global $mya;
  
  $fbo = $mya->sponsored;
  $hasCats = r\hasCats($mya->uid) ?: 0;

  $pay = in($type, 'pay both');
  $charge = (in($type, 'charge both') and (!$hasCats or $mya->admNonmemberTx)); // don't show charge button for insider org, except to authorized admin
  list ($payDesc, $chargeDesc) = [t('Pay'), t('Charge')];
  $opDesc = $pay ? $payDesc : $chargeDesc;
  
  $selling = explode("\n", $mya->selling ?: '');
  $purpose = $purpose ?: ($charge ? nni($selling, 0) : '');
  
  focusOn($who ? 'amount' : 'who');

  $nonmember = ($mya->admNonmemberTx and $nonmember) ? 1 : 0; // nonmember=1 in the URL (from node's form): open on Non-member
  $mem = $mya->admNonmemberTx ? rentRadios('mem', $nonmember, ray(t('Member Non-member'))) : '';
  $title = $mem ? item($opDesc, NBSP, '', suffix($mem)) : $opDesc;

  if ($mya->co) {
    $buttons = $pay ? btnOpt('/tx/pay/payments', t('Upload Payments'), 'w-pay') : '';
    if ($pay) $buttons .= btnOpt('/tx/pay/payroll', t('Upload Payroll'), 'w-pay');
    if ($charge) $buttons .= btnOpt('/tx/charge/invoices', t('Upload Invoices'), 'w-charge');
  } else $buttons = NULL;
  
  $who = textFld(t('Who:'), [t('Name, id, email, or phone')], dft(nn($who)));

  $fullName = textFld(t('Full Name:'), [t('Full name properly capitalized')]);
  $address = textFld(t('Postal Addr:'), [t('Number and street')]);
  $city = textFld(t('City:'), [t('Postal city')]);
  $state = stateFld(NULL, ''); // should be always possible
  $zip = textFld(t('Zip:'), [t('Postal code')]);
  $phone = phoneFld(t('Phone:'), [t('Phone number')]);
  $email = emailFld(t('Email:'), [t('Email address')]);
  $addr = fieldSet('addr', compact(ray('fullName address city state zip phone email')), BARE);

  $suffix = t('This is: ')
  . rent(boxFld('isGift', '', t('a donation'), NULL, notab()))
  . rent(boxFld('isLoan', '', t('a short-term loan'), NULL, notab()));
  
  $amount = numFld(REQ . t('Amount:'), [t('Amount')], dft($amount) + vmin(.01) + suffix($suffix));
  $purpose = textFld(REQ . t('For:'), [t('Purpose or description of goods and services')], dft(nn($purpose)));
  $by = radiosFld(t('Method:'), '', dft(0), ray(tr(PAYBY_OPTS)));
  $ckNum = textFld(t('Ck Number:'));
  $ckDate = dateFld(t('Ck Date:'));
  
//  $cat = ($mya->sponsored and !in($mya->id, r\cgsOwnUids()))? fboCatFld('', 'OUT') : ($hasCats ? catFld() : NULL); // note that fbo income gets categorized automatically, so jsx hides this
  $cat = $mya->sponsored? fboCatFld('', 'OUT') : ($hasCats ? catFld() : NULL); // note that fbo income gets categorized automatically, so jsx hides this
  $start = dateFld(t('Date:'));
  $period = rendA('period', selectFld(BARE, '', dft(''), r\recurRay(FALSE, PERIODS_PLURAL)));
  $periods = intFld(t('Every:'), '', dft(0) + suffix($period));
  $end = dateFld(t('Ending:'), t('Leave blank for "never". You can end it at any time at <%a>History / Automated Payments</a>.', '_a', atag('/history/recurring')));
  
  $advanced = item(btnOpt('', t('schedule'), 'btn-delay') . btnOpt('', t('repeat'), 'btn-repeat'));
  $submit = t('Submit');

  list ($field, $question, $selfErr) = ['who', t(' %amount to %name?'), 'self-tx'];
  // duplicate scraps.js's question, restrict, and allowNonmember in whoFldSubmit() for testing
  w\whoFldSubmit($field, $opDesc . $question, $selfErr, $pay ? ':IS_OK' : '', ray('allowNonmember custom', $charge, 1));
  
  $admin = $mya->admNonmemberTx;
  list ($byDft, $byCheck) = [B_ACH, B_CHECK];
  $porch = $type == 'both' ? 'dashboard' : $type; // from the form type, not the URL: the JS shows the charge form for any porch but dashboard or pay (/dashboard/simple)

  jsx('tx', compact(ray('porch field question selfErr payDesc chargeDesc fbo admin hasCats byDft byCheck nonmember')));
  
  $paying = hidFld($pay);
  $hasCats = hidFld($hasCats);
  $form = cgform(compact(ray("title buttons who addr amount purpose by ckNum ckDate cat start periods end advanced submit paying hasCats")));

  return $form;
}

function formTx_validate($form, &$sta) {
  global $mya;
  $info = just('amount purpose start end periods paying who fullName address city state zip phone email ckDate isGift isLoan', $sta['input'], NULL);
  extract($info);
/*  if (mb_strpos($who, '@') and !u\validEmail($email = $who)) return txErr('bad email', compact('email'), 'who');
  if (!$a = w\whois($who, 'who', $info, 'self-tx', $paying)) return FALSE;
  $uid = $a->id; */
  if (!$who) {
    if (!$paying and !$mya->admNonmemberTx) return txErr(t('Only authorized %PROJECT admins can charge non-members.'));
    if ($err = u\badName($fullName)) return txErr($err, ['field' => 'fullName'], 'fullName');
    if ($zip and $err = u\badZip($zip)) return txErr($err, 'zip');
    if ($phone and $err = u\badPhone($phone)) return txErr($err, 'phone');
    if ($email and !u\validEmail($email)) return txErr('bad email', 'email');
    if ($ckDate and $err = u\badDate($ckDate)) return txErr($err, 'ckDate');
  }
  
  if ($bad = txBad($sta['input'])) return txErr(...$bad);
  u\preray(compact(ray('fullName zip phone ckDate')), $sta['input']);
}

/**
 * Check the amount, dates, gift and loan of a payment or charge typed on the web, and make the amount and dates numbers in $in.
 * Used by this form and by node's (see cgpayPay).
 * @return [message, field] for the first problem, or NULL
 */
function txBad(&$in) {
  global $mya;
  extract(just('amount start end periods isGift isLoan', $in, NULL));
  if ($err = u\badAmount($amount, '>0')) return [$err, 'amount'];
  foreach (ray('start end') as $k) if ($$k and $err = u\badDate($$k, txEarliest())) return [$err, $k];
  if (($start > now() or $periods > 0) and $isLoan) return [t('A loan cannot be delayed or repeated.'), 'err'];
  if ($isGift and $isLoan) return [t('A payment cannot be both a gift and a loan.'), 'err'];
  u\preray(compact(ray('amount start end')), $in);
}

/**
 * The earliest date a transaction may have: today, or 3 months back for an admin who may edit transactions (a payment dated earlier).
 */
function txEarliest() {global $mya; return $mya->admEditTx ? today() - 3 * MONTH_SECS : today();}

/**
 * The categories to choose from when the current account pays (or charges), as PHP's form offers them: none when its transactions
 * get no category, or when they are a sponsored account's income (categorized automatically).
 */
function txCats($paying) {
  global $mya;
  if (!r\hasCats($mya->uid) or ($mya->sponsored and !$paying)) return [];
  return $mya->sponsored ? fboCatChoices('OUT') : db\keyed('id, category', 'tx_cats', '`show`');
}

function txErr($msg, $subs = [], $fldName = 'err') {return say(tr($msg) . ' ' . backButton(), $subs, $fldName);}

function formTx_submit($form, &$sta) {
  global $mya;

  extract($input = just('amount purpose period periods start end goods paying hasCats who fullName address city state zip phone email cat isGift isLoan by ckNum ckDate', $sta['input'], NULL));
//  if (mb_strpos($who, '@')) return w\go('/charge/nonmember/' . u\urlify(serialize($input)));
  if (r\hasCats($mya->uid) and $cat) $input['cat'] = $cat = ($paying and $who) ? [$cat, NULL] : [NULL, $cat]; // if $paying and !$who, cat is cat2 with a negative amount

  if (!$who) {
    u\EXPECT($paying or $mya->admNonmemberTx, 'hasCats income by non-admin');
    be\fboTx($input, FALSE); // non-member transaction by check or direct ACH
    w\say('info saved');
    return go('dashboard');
  }
/*
  if (!$who) {
    if ($mya->sponsored) return fboTx($input); // non-member transaction by check or direct ACH
    $payerName = $mya->fullName;
    de bug(compact(ray('fullName payerName email amount purpose')));
  }
*/
  [$ok, $msg] = txSend($input, whoId($sta));
  say($msg, $ok ? '' : 'err');
  return go('dashboard');
}

/**
 * Pay or charge account $uid now, later or repeatedly, as typed on the web ($in: the fields txBad checked, with paying and purpose).
 * Used by this form and by node's (see cgpayPay). Notes on the way are said; the outcome is returned.
 * @return [ok, message]
 */
function txSend($in, $uid) {
  global $mya;
  extract(just('amount purpose period periods start end goods paying cat isGift isLoan', $in, NULL));
  $a = r\acct($uid);
  u\setDft($goods, FOR_GOODS);
  $delay = ($start > today());
  $repeats = ($periods > 0);
  if ($a->sponsored and !$mya->admin) $isGift = TRUE; // eventually hide the donation checkbox for sponsored orgs

  $DBTX = \db_transaction();
  
  if ($delay or $repeats) { // delaying or repeating, so create a rule template
    if ($end) $end = tomorrow($end) - 1; else $end = NULL; // end at end of day, not start of day
    list ($action, $thing, $way) = $paying ? [ACT_PAY, t('payment'), 'from to'] : [ACT_CHARGE, t('invoice'), 'to from'];
    $info = ray($way, $mya->id, $uid);
 
    if ($repeats) {
      // warn user if they already have a repeating transaction like this with this other account
      $where = "tm.from=:from AND tm.to=:to AND action=:ACT_PAY AND period<>:PER_1 AND IFNULL(end, :NOW + 1) > :NOW";
      if (!$delay and db\exists('tx_timed tm', $where, $info)) say(t('Note: You also have another active recurring transaction with %otherName. Go to <%a>History / Recurring Payments</a> to manage your recurring transactions.', 'otherName _a', $a->fullName, atag('/history/recurring')));
      $repeatSubs = ray('often', r\recurDesc($period, $periods));
      $repeatMsg = 'repeats';
    } else list ($periods, $period) = [1, PER_1];
    
    if (!$start) $start = today(); // handle ''
    $info += compact(ray('action amount purpose period periods start end'));
    
    if ($isGift) $info['flags'] = u\bit(B_GIFT);
    $recursId = db\insert('tx_timed', $info, 'id');
  }
  
  if ($delay) { // delaying, so do nothing now but create a template for the thing (repeating or not)
    $msg = 'thing scheduled';
    $subs = ray('thing who start', $thing, $a->fullName, fmtDt($start));
    $a->tell($msg, $subs, '', $paying ? SEND_OUT : SEND_IN);
    $ok = TRUE;
  } else { // no delay, transact now
    $data = [];
    if ($start and $start < today()) $data['created'] = $start; // admin chose a date in the past
    if ($cat) $data += compact('cat');
    if ($isGift) $data['gift'] = TRUE;
    if ($isLoan) $data['shortloan'] = TRUE;
    
    $z = $paying
    ? $mya->payApproved($uid, $amount, $purpose, $goods, $data, $repeats ? $recursId : NULL)
    : be\invoice($mya, $a, $amount, $purpose, $goods, $data, $repeats ? $recursId : NULL);
    extract(just('ok msg subs', $z));
  }

  unset($DBTX);

  if ($repeats) {$msg .= "|$repeatMsg"; $subs += $repeatSubs;}
  return [$ok, tr($msg, $subs)];
}
