<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

/**
 * Display details about one transaction.
 * @param string $args: URL parameter list:
 *   int xid: transaction ID
 *   int eid: entry pair ID (defaults to E_PRIME, E_BANK, or E_OUTER -- whichever exists)
 *   string return: u\pry'd url to return to (or empty)
 */
function formTxDetail($form, &$sta, $args = '') {
  global $mya; $myid = $mya->id;
  
  extract(just('xid eid return', $args, NULL));

  list ($eidCrit, $eidV) = $eid ? ['ABS(t.eid)=:eidV', $eid] : ['t.type IN (:eidV)', E_PRIMES];
  $where = "xid=:xid AND $eidCrit";
  $subs = compact(ray('xid eidV'));

  if (!$orig = db\get('*', 'txs_ever t', $where, $subs)) {
    if ($deletedOn = db\get('deleted', 'txs_deleted t', $where, $subs)) return softErr(t('tx deleted', 'on', fmtDt($deletedOn)));
    return softErr('no such tx'); // for now just show main transaction
  }
  extract(just('uid1,uid2', $orig));
  
  if ($myid == $uid1) {
    $uid = $uid2; // set $uid to other account
  } elseif ($myid == $uid2) {
    $uid = $uid1; // set $uid to other account
  } else { // not my transaction, so choose me and you however is easy
    if (!$mya->admRegion) return softErr(t('That transaction is not one of yours.'));
    $uid = in($uid1, EXTERNAL_UIDS) ? $uid1
         : (r\hasCats($uid1) ? $uid2 // be sure to supply cat dropdown if appropriate
         : (r\hasCats($uid2) ? $uid1
         : ($uid1 <= UID_CANON9 ? $uid2 : $uid2) ));
  }

  $toMe = ($uid == $uid1); // to me if other (uid) is the "from" account
  $a = r\acct($uid);
  list ($me, $you) = u\order($toMe, 2, 1);
  [$self, $by] = [t('self'), t('by ')];

  $sql = <<< X
    SELECT t.created, t.channel, t.boxId, t.amt, t2.pid, t.type, t.for$me AS forMe, t.for$you AS forYou, t.cat$me AS cat, c.category,
      uMe.uid AS meId, eid, recursId, rule, reversesXid, t.flags, t.deleted,
      uMe.fullName as meNm, IF(t.agt$me=t.uid$me, '', CONCAT(' ($by', agtMe.fullName, ')')) AS meAgt,
      uYou.fullName as youNm, IF(t.agt$you=t.uid$you, '', CONCAT(' ($by', agtYou.fullName, ')')) AS youAgt,
      p.fullName as nonMemberName
    FROM txs_ever t LEFT JOIN txs2 t2 USING(xid)
    LEFT JOIN users uMe ON uMe.uid=t.uid$me
    LEFT JOIN users uYou ON uYou.uid=t.uid$you
    LEFT JOIN people p ON p.pid=t2.pid
    LEFT JOIN users agtMe ON agtMe.uid=t.agt$me
    LEFT JOIN users agtYou ON agtYou.uid=t.agt$you
    LEFT JOIN tx_cats c ON c.id=t.cat$me
    WHERE $where
    ORDER BY t.type LIMIT 1
X;
  if (!$tx = db\q($sql, $subs)->fetchAssoc()) return softErr('no such tx'); // for now just show main transaction
  extract($tx);
  $meA = r\acct($meId);
  
  list ($fullName, $addr, $phone, $email)
    = ($uid1 == UID_OUTER and $toMe) ? r\pContactInfo($pid) : [$a->fullName, $a->postalAddr, $a->phone, $a->email];

  [$youWay, $meWay] = u\order($toMe, t('From:'), t('To:'));
  [$youPOV, $mePOV] = ['', ' *']; // whose point of view
  $title = t('Transaction #%xid', compact('xid'));
  if ($deleted) $title .= t(' <b class="loud">DELETED</b> ') . fmtDt($deleted);
  $created = editIf($mya->admEditTx, 'datetime', t('Date/Time:'), $created, fmtDt($created) . ' ' . fmtTime($created));
  if ($uid1 == UID_OUTER and $nonMemberName) ${$meId == UID_OUTER ? 'meNm' : 'youNm'} = $nonMemberName . t(' (non-member)');
  [$suffixYou, $suffixMe] = $mya->admEditTx ? u\order($toMe, buttino('', t('Re-thank')), '') : ['', ''];
  $nmYou = item("$youNm$youAgt$youPOV $suffixYou", $youWay);
  
  if (!$toMe) $amt = -$amt; // get amount to me (negate if from me)
  $amount = editIf($mya->admEditTx, 'num', t('Amount:'), $amt, u\fmtAmt($amt), short() + vmin(-999999));
  $addr = ($toMe or $mya->admin) ? item($addr, t('Postal Addr:')) : NULL; // no addr for people we pay
  $email = item($email, t('Email:'));

  $cat = ($mya->admEditTx and r\hasCats(${"uid$me"}))
  ? (($mya->sponsored and !$mya->admV and FALSE) ? fboCatFld($cat, $toMe ? 'IN' : 'OUT') : catFld($cat, '')) // admV lets you choose ANY category (removed -- all admins with editTx permission must see all cats)
  : ($category ? item(str_replace(FBO_OUT_HDR, '', $category), t('Category:')) : NULL);
  
  $description = editIf($mya->admEditTx, '', t('For:'), $forMe);
  $forSame = hidFld($forMe == $forYou);
  
  $boxMsg = t(' -- <b>Box</b> #%boxId', compact('boxId'));
  $version = $channel == TX_APP ? t(' (v. %version)', 'version', db\get('version', 'r_boxes', ray('id', $boxId))) : '';
  $chan = item(ray(TX_CHANNELS)[$channel] . $boxMsg . $version, t('Channel:'));
  $flags = editIf($mya->admEditTx, '', t('Flags:'), $flags, '', short() + suffix(u\bits($flags, TX_FLAGS)));
  $nmMe = item("$meNm$meAgt$mePOV $suffixMe", $meWay);

  if ($mya->admEditTx) {
    $phone = item($phone ? u\fmtPhone($phone) : '', t('Phone:'));
    $entryType = selectFld(REQ . t('Type:'), '', short() + dft($type), ray(E_TYPES));
    $recursId = intFld(t('Recurs Id:'), '', short() + dft($recursId));
    $rule = intFld(t('Rule:'), '', short() + dft($rule));
    $suffix = ($deleted == 0 and $reversesXid and !in($uid2, [UID_OUTER, UID_BANK])) ? suffix(buttino('', t('Delete this reversed transaction pair'))) : [];
    $reversesXid = intFld(t('Reverses Xid:'), '', short() + dft($reversesXid) + $suffix);

    $ids = db\keyed('DISTINCT ABS(id), entryType', 'tx_entries', compact('xid'));
    foreach ($ids as $id => $etyp) $eids[] = lnk("/history/transaction/xid=$xid&eid=$id&return=$return", ray(E_TYPES)[$etyp]);
    $suffix = join(' ', nn($eids, []));
    if (nni($ids, $eid) != E_PRIME) $suffix .=  ' ' . buttino('', t('Delete this auxiliary transaction'));

    jsx('txdetail', ray('xid eid url', $xid, $eid, $return ? u\dePry($return) : ''));
    $submit = submit(t('Update'), '', '', suffix($suffix));
    foreach (ray('toMe xid eid') as $k) $$k = hidFld($$k);
  } else $phone = $entryType = $submit = $toMe = $xid = $eid = $recursId = $rule = $reversesXid = NULL;

  $return = hidFld($return);
  $back = item(w\backButton());
  $orig = hidFld($orig);

  return cgform(compact(ray('title created amount description nmYou nmMe addr email phone forSame cat chan flags recursId rule reversesXid entryType submit back toMe xid eid return orig')));
}

function formTxDetail_validate($form, &$sta) {
  global $mya;
  extract(just($fields = 'xid created amount recursId reversesXid orig', $sta['input'])); // no dft!! (see next line)
  foreach (ray('recursId rule reversesXid') as $k) if (isset($$k) and !$$k) $$k = NULL;
  
  if ($created and $err = u\badDate($created, today() + 2 * DAY_SECS - 48 * MONTH_SECS, tomorrow())) return say($err, 'created');
  if ($mya->admEditTx and min($created, nni($orig, 'created')) < getV(VAR_CLOSE_BOOKS)) return err(t('You cannot change this transaction without first changing the "close books" date.'));
  
  if ($amount and $err = u\badAmount($amount, '!=0')) return say($err, 'amount');
  if ($amount and $amount != nni($orig, 'amt') and db\get('deposit', 'txs2', 'xid=:xid AND pid IS NULL', compact('xid'))) return err(tr('deposit amt unchangeable'), 'amount');
  tweakSta($sta, compact(ray($fields)));
}

/**
 * Return the fields of a transaction that an admin can change (from the base tables, because the views leave out odd entry types).
 * @param int $xid: transaction ID
 * @param int $eid: ID of the payee's entry (the payer's has the opposite sign)
 */
function txFields($xid, $eid) {
  $sql = <<< X
    SELECT e2.amount AS amt, created, e2.entryType AS type, e1.cat AS cat1, e2.cat AS cat2,
      e1.description AS for1, e2.description AS for2, e2.rule, recursId, reversesXid, flags
    FROM tx_hdrs_all h JOIN tx_entries_all e2 USING(xid) JOIN tx_entries_all e1 ON e1.id=-e2.id
    WHERE h.xid=:xid AND e2.id=:eid
X;
  return db\q($sql, compact(ray('xid eid')))->fetchAssoc() ?: u\FAIL('no such tx entry');
}

/**
 * Handle changes to the transaction.
 * Every changed field gets logged in the "changes" table, by comparing the transaction before and after.
 * The form shows the date without seconds, so the original date is kept unless the minute changed.
 */
function formTxDetail_submit($form, &$sta) {
  global $mya;
  $input = $sta['input'];
  extract(just('amount toMe forSame eid return cat orig created xid rule', $input, ''));
  list ($eidMe, $eidYou) = u\order($toMe, $eid, -$eid);
  $old = txFields($xid, $eid);
  if (date('YmdHi', $created) == date('YmdHi', $old['created'])) $input['created'] = $created = $old['created'];
  $amt = $toMe ? $amount : -$amount;
  $bankAmt = function() use ($eid) {return db\get('amount', 'tx_entries_all', 'id=:id', ray('id', abs($eid)));}; // always the toMe amount
  $oldAmt = $bankAmt();

  $DBTX = \db_transaction();
  if ($hInfo = just('xid created recursId reversesXid flags', $input)) db\update('tx_hdrs_all', $hInfo, 'xid');
  if (now() - $created > 3 * MONTH_SECS) say(t('WARNING: This transaction is more than 3 months in the past.'));

  $info = just('entryType amount description cat rule', $input, NULL);
  foreach (ray('cat rule') as $k) if (!$$k) $info[$k] = NULL; // '' (no value chosen) must be NULL; crashes otherwise
  $info['id'] = $eidMe;
  db\update('tx_entries_all', $info, 'id');
  $subs = ray('id cat', -$eidMe, CAT_CG2CG);

  if ($cat == CAT_CG2CG) {
    db\update('tx_entries_all', $subs, 'id'); // cg2cg transfer means cats are both CG2CG
  } elseif (db\exists('tx_entries_all', $subs)) {
    $subs['cat'] = NULL;
    db\update('tx_entries_all', $subs, 'id'); // if this one isn't CG2CG, the other can't be either
  }
  
  extract(just('cat1 cat2 uid1 uid2 flags created type amt', $orig, NULL), EXTR_PREFIX_ALL, 'o');
  if ($mya->admEditTx and u\getBit($o_flags, B_QBOK) 
    and ($cat != ($toMe ? $o_cat2 : $o_cat1) or $created != $o_created or $amt != $o_amt)
    and (r\hasCats($o_uid1) or r\hasCats($o_uid2))) { // cat changed, re-export to QBO
    require_once(R_ROOT . '/classes/qb.class');
    db\setFlag('tx_hdrs_all', $xid, B_QBOK, FALSE); // resend this xid to QBO (do this before delQbTx)
    $qb = new \QB(QBO_CREDS, FALSE);
    $qb->delQbTx("cg#$xid"); // delete this xid from QBO
    setV(VAR_SETCAT_DT0, min(today($created), getV(VAR_SETCAT_DT0, now()))); // tell setCats when to start
  }

  $info['id'] = -$eidMe;
  $info['amount'] = -$amount;
  unset($info['cat']);
  if (!$forSame) unset($info['description']); // don't change the other description if there was a difference already
  db\update('tx_entries_all', $info, 'id');

  $newAmt = $bankAmt();
  if (in($old['type'], [E_BANK, E_OUTER]) and $newAmt != $oldAmt and db\exists('txs2', ray('xid amount', $xid, $oldAmt))) {
    db\update('txs2', ray('xid created amount', $xid, $created, $newAmt), 'xid'); // keep the bank transfer the same as the ledger
  }

  $new = txFields($xid, $eid);
  if (isset($input['flags'])) $new['flags'] = $input['flags']; // what the admin chose (we may have changed B_QBOK)
  foreach ($old as $k => $v) if ("$v" !== "$new[$k]") {
    db\insert('changes', ray('table rid field oldValue newValue changedBy', 'txs', $xid, $k, $v, $new[$k], $mya->agentId)); // changing uid1 AND uid2 is not allowed
    if (in($k, 'amt created')) db\setFlag('tx_hdrs_all', $xid, B_CHANGED, TRUE);
  }

  unset($DBTX);
  
  if ($rows = svar('catsList')) { // called from formSetCats
    unset($rows[$eidMe]);
    svar('catsList', $rows);
  }

  return w\go($return ? u\dePry($return) : ($mya->admin ? 'sadmin/panel' : 'history/transactions'));
}
