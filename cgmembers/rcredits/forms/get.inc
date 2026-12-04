<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

/**
 * Transfer from bank to CG or vice versa.
 */
function formGet($form, &$sta, $args = '') {
  global $mya;
  global $base_url;
  
  if (!$mya->hasBank) return w\go('/settings/fund');
  
  \drupal_page_is_cacheable(false); // suppress caching, so buttons work right
  extract(just('cancel expedite', $args, NULL));
  if ($cancel and $mya) return cancelTx($cancel);
  if ($expedite and $mya and $mya->admRegion) {
    be\completeUsdTx($expedite);
    be\usdTxFollowup($expedite);
    return sayEmpty(t('Bank transfer successfully expedited.'));
  }
  
  $title = t('Transfer Funds');
  $subtext = t('<p>It may take up to 4 business days to transfer funds (3 if you submit your request before 2pm Eastern US Time). If you have an emergency and need funds immediately, talk to us.</p>');
  
  if (!$mya->sponsored) $subtext = t('<p>When you transfer funds FROM your bank account, you are buying Common Good credit. That credit is backed partly by Dollars in your Common Good Community\'s Dollar Pool and partly by collateral, including promises of members and member organizations [<%aBacking>more about backing</a>].</p>', '_aBacking', atag('/help/backing-common-good-credits')) . $subtext
    . t('<p>To refill your %PROJECT Account automatically (or not), as needed, adjust your "refills" setting on the <%aSettings>Banking Settings</a> page.</p>', '_aSettings', atag('/settings/fund'));

  $avail = transferAvail($mya);

  foreach (transfersInProcess($mya) as $k => $amt) {
    $where = transferWhere($k);
    $xid = ($mya->admRegion and in($k, 'in other')) ? db\get('xid', 'txs2_bank', $where . ' AND completed=0 AND amount=' . $amt, ray('uids', $mya->uids)) : '';
    $expedite = $xid ? ' ' . buttino('/get/expedite=' . $xid, t('Expedite')) : '';
    $link = $k == 'other' ? t('(not cancelable)') : buttino("/get/cancel=$k", t('Cancel'));
    $text = $k == 'out' ? t('%link %amt from %PROJECT to your bank account.')
    : (t('%link %amt from your bank account to %PROJECT.') . $expedite);
    $wait = tr($text, 'amt _link', u\fmtAmt($amt), $link);
    $waiting[] = "<span>$wait</span>";
  }

  $waiting = nn($waiting)
  ? t('You have bank transfer requests in process: <br>') . join('<br>', $waiting)
  : t('You have no pending bank transfer requests.');
  $waiting = item($waiting, t('Pending:'));

  $balance = u\fmtAmt($mya->balance);
  $credit = u\fmtAmt(-$mya->floor);
  $cashoutable = u\fmtAmt($mya->id == CGID ? $avail : max(0, min($mya->balance, $avail)));
 
  $balances = item(t('balances', compact(ray('balance credit cashoutable'))), t('Balance:'));
  $amount = numFld(t('Amount $'), t('Transfer how much?') . ($mya->admin ? t(' (no limit for admin)') : ''));
  $cat = $mya->sponsored ? fboCatFld('', 'OUT') : NULL; // fbo income gets categorized automatically

  $arrow = '<span class="glyphicon glyphicon-arrow-right"></span>';
  $get = submit(BARE . t('Bank %m CG', '_m', $arrow));
  $put = submit(BARE . t('CG %m Bank', '_m', $arrow));
  $actions = fieldSet('actions', $mya->sponsored ? compact('put') : compact('get', 'put'));

  return cgform(compact(ray('title subtext waiting balances amount cat actions')));
}
  
function formGet_validate($form, &$sta) {
  global $mya;
  if ($err = amtErr('amount', $sta)) return say($err, 'amount'); // negative caught by < R_ACHMIN in transferErr
  $amount = $sta['input']['amount'];
  if ($err = transferErr($mya, op($sta) == 'get' ? $amount : -$amount)) return say($err[0], $err[1], 'amount');
}
  
function formGet_submit($form, &$sta) {
  global $mya;

  extract(just('amount cat', $sta['input'], NULL));

  list ($xid, $amtDone, $completed, $report) = $mya->bank(op($sta) == 'get' ? $amount : -$amount, t('as soon as possible'), ray('explicit cat', TRUE, $cat));
  say($report); // expanded message
  return go('get'); // required for testing
}

/**
 * Cancel the given transfer.
 * @param int $way: in or out (relative to Common Good)
 */
function cancelTx($way) {
  global $mya;
  foreach (cancelTransfers($mya, $way) as $xid) say('bank tx canceled', compact('xid'));
  return w\go('/get'); // don't leave the cancelation on the URL (submitting like that cancels the future)
}

/**
 * Cancel the account's transfer requests in the given direction that have not gone to the bank yet, tell the account and the admins, and return their transaction ids.
 * @param string $way: in or out (relative to Common Good)
 */
function cancelTransfers($a, $way) {
  $xids = [];
  while ($xid = db\get('xid', 'txs2_bank', transferWhere($way), ray('uids', $a->uids))) {
    $crit = compact('xid');
    db\del('txs2_bank', $crit);
    r\tellAdmin("canceled bank transfer xid #$xid: $a->fullName ($a->mainQid)");
    $a->tellInOut($way == 'in', 'bank tx canceled', $crit);
    $xids[] = $xid;
  }
  return $xids;
}

/**
 * Return the most the account may transfer to its bank now: what it has (not counting connected accounts), within each period's limit and the bank's daily limit.
 */
function transferAvail($a) {
  $avail = $a->avail(FOR_USD); // drawing from connected accounts not allowed
  if ($a->id != CGID) foreach (ray(BANK_TX_LIMITS) as $days => $limit) {
    $sofar = db\get('-SUM(amount)', 'txs2_bank', 'payee=:myid AND amount<0 AND created>:date', ray('myid date', $a->id, strtotime("-$days days")));
    $avail = min($avail, $limit - $sofar, r\bankData()->maxDailyAchOut);
  }
  return $avail;
}

/**
 * Return why the account may not ask for a transfer of $amount (positive: from its bank, negative: to its bank), as [message key, subs], or '' if it may.
 * The one set of rules for the Transfer Funds page, the store app and node's website.
 */
function transferErr($a, $amount) {
  if (!$a->hasBank) return ['no bank', []];
  $amt = abs($amount);
  if (!$a->admin and $amt < R_ACHMIN) return ['bank too little', []];
  if ($amount > 0) {
    $max = r\bankData()->maxDailyAchIn;
    return $amt > $max ? ['too much in', ray('max', u\fmtAmt($max))] : '';
  }
  $avail = transferAvail($a);
  if ($a->id != CGID and $amt > ($a->admin ? max($avail, round($a->balance, 2)) : $avail)) return ['short put' . ($a->cttyRewardy ? '|short cash help' : ''), ['max' => u\fmtAmt($avail)]];
  if (round($a->balance - $amt, 2) < $a->minimum and $a->refill) return ['change min first', []];
  return '';
}

/**
 * Return the account's transfers in process, by kind: in and out (not yet gone to the bank, so cancelable) and other (on the way in, not cancelable), each the total amount.
 */
function transfersInProcess($a) {
  $res = [];
  foreach (ray('in out other') as $k) if ($amt = db\sum('ABS(amount)', 'txs2_bank', transferWhere($k), ray('uids', $a->uids))) $res[$k] = round($amt, 2);
  return $res;
}

/**
 * Return the txs2_bank criteria for an account's transfers in process of the given kind (in, out or other, see transfersInProcess).
 */
function transferWhere($k) {
  return 'payee IN (:uids) AND txid>0 AND ' . (in($k, 'in other') ? 'amount>0' : 'amount<0') . ($k == 'other' ? ' AND deposit<>0 AND completed=0' : ' AND deposit=0');
}
