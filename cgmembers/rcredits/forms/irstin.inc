<?php
namespace CG\Web;

use CG as r;
use CG\Util as u;
use CG\DB as db;
use CG\Web as w;

const TIN_PAID_YEARS = 2; // members paid through Common Good in this many years may be checked (26 CFR 31.3406(j)-1(a): a payee who has received or is likely to receive a reportable payment)
const TIN_CHUNK = 200; // members per call to the node app

/**
 * The IRS SSN check (TIN Matching, done by the node app) for existing members: queue those not yet checked for the
 * node app's daily run (the TIN Matching API), or put them in a bulk file to upload on the IRS's web screen, and record
 * the IRS's result file. Their SSNs are encrypted with the V key, so this needs a super admin signed in with it.
 */
function formIrsTin($form, &$sta) {
  $title = t('IRS SSN Check');
  $s = r\nodePost('/api/tin/status') ?: [];
  $queued = join(', ', array_map(function ($q) {return "$q[how] ($q[status]): $q[n]";}, nni($s, 'queued') ?: [])) ?: t('none');
  $subtext = t('<p>The IRS checks that each member\'s legal name and SSN match its records (TIN Matching). New members are checked when they type their SSN. Here: the members paid through %PROJECT in the past %years years whose SSN the IRS has not checked yet (%n).</p><p>TIN Matching is %on. Waiting now: %queued. Sent in the past 24 hours: %sent.</p>',
    'years n on queued sent', TIN_PAID_YEARS, count(tinCandidates(FALSE)), nni($s, 'on') ? t('on') : t('OFF (no IRS Client ID)'), $queued, nni($s, 'sentToday') ?: 0);
  $queue = submit(t('Queue them for the IRS API'));
  $bulk = submit(t('Make a bulk file instead'));
  $file = fileFld(t('IRS result file:'), t('The bulk TIN Matching result file, as downloaded from the IRS mailbox.'));
  $result = submit(t('Record the result file'));

  return cgform(compact(ray('title subtext queue bulk file result')));
}

function formIrsTin_submit($form, &$sta) {
  $op = op($sta);
  if ($op == 'result') {
    $data = uploadFile(NULL, 'text/plain', 'file');
    if (!is_array($data)) return err($data, 'file');
    $res = r\nodePost('/api/tin/result', ['text' => file_get_contents($data['path'])]);
    u\deleteFile($data['path']);
    return $res === FALSE ? err(t('The node app did not answer.')) : say(t('Recorded: %recorded. Skipped (no check fits the line): %skipped.', $res));
  }

  if (!in($op, ['queue', 'bulk'])) return;
  if (!$items = tinCandidates()) return say(t('No members to check.'));
  if ($op == 'queue') {
    foreach (array_chunk($items, TIN_CHUNK) as $chunk) {
      if (($res = r\nodePost('/api/tin/queue', ['how' => 'backfill', 'items' => $chunk])) === FALSE) return err(t('The node app did not answer.'));
      if (nni($res, 'off')) return err(t('TIN Matching is off (no IRS Client ID), so nothing was queued. Make a bulk file instead.'));
    }
    return say(t('Queued for the IRS API: %n. The node app sends them in its daily run.', 'n', count($items)));
  }

  $file = '';
  foreach (array_chunk($items, TIN_CHUNK) as $chunk) {
    if (($res = r\nodePost('/api/tin/bulk', ['items' => $chunk])) === FALSE) return err(t('The node app did not answer.'));
    if ($part = nni($res, 'file')) $file .= ($file ? "\r\n" : '') . $part;
  }
  u\beginDownload('TIN Match ' . fmtDt(now(), 'yyyyMMdd') . '.txt'); // the IRS refuses file names with dots or underscores before .txt
  header('Content-Type: text/plain');
  if (test()) {global $testDownload; return $testDownload = $file;}
  echo $file;
  exit();
}

/**
 * The individual members paid through Common Good in the past TIN_PAID_YEARS years whose SSN the IRS has not answered for:
 * [[uid, ssn, name], ...] (with $ssns FALSE, just their uids). Reading SSNs needs the V key.
 */
function tinCandidates($ssns = TRUE) {
  $since = now() - TIN_PAID_YEARS * YEAR_SECS;
  $uids = db\q("SELECT DISTINCT t.uid2 FROM txs_noreverse t JOIN users u ON u.uid=t.uid2 WHERE t.created>:since AND t.type NOT IN (:E_BANK,:E_OUTER,:E_REBATE) AND u.activated AND NOT u.:IS_CO", compact('since'))->fetchCol();
  $items = [];
  foreach ($uids as $uid) {
    $a = r\acct($uid);
    if (is_array($d = $a->ssnData) and is_array(nni($d, 'irs'))) continue;
    if (!$ssns) {$items[] = $uid; continue;}
    if (u\crypted('V', $id = (string) $a->federalId)) continue; // no V key after all: never send ciphertext's digits
    $ssn = preg_replace('/\D/', '', $id);
    if (strlen($ssn) == 9) $items[] = ['uid' => (int) $uid, 'ssn' => $ssn, 'name' => $a->legalName ?: $a->fullName];
  }
  return $items;
}
