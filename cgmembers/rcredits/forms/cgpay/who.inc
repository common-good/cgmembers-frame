<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/tx.inc';
include_once R_ROOT . '/forms/api.inc';
include_once R_ROOT . '/forms/tx.inc';


/**
 * /cgpay/who: find the account a member means to pay or charge on node's form, as PHP's form does (be\identify): a name or part of one,
 * an account ID, an email address, a phone number, or a name "@" a postal code or city.
 *   body: {ssid, intent: pay|charge, q, purpose}; with list: 1, the suggestions while the member types (at most 10, none for fewer than 3 characters);
 *     or {ssid, intent, uid}, an account chosen from the suggestions (for its list of descriptions)
 *   200 {ok: true, uid, name, selling, purpose?, cat?} (one account; selling: its list of descriptions; for an account whose transactions
 *     get a category, as PHP's form suggests them: purpose, a description when none was typed, and cat, the likely category), {ok: true, which: [{uid, name}]} (several, or the suggestions),
 *     or {ok: false, message} (none, or only the member's own account)
 *   400 bad intent or nothing to find; 401 {error: bad-session}
 * Paying finds only active accounts.
 */
function cgpayWho() {
  if (($in = appIn()) === FALSE) return;
  extract(just('intent q list uid purpose', $in, ''));
  $q = trim((string) $q);
  if (!in($intent, 'pay charge') or ($q === '' and !(int) $uid)) return exitJust(X_SYNTAX);
  if (!appWho($in)) return;
  global $mya;
  $restrict = $intent == 'pay' ? ':IS_OK' : '';

  if ($list) return whoWhich(mb_strlen($q) < 3 ? [] : array_slice(be\identify($q, $mya, 'self-tx', $restrict, TRUE), 0, 10));
  if ((int) $uid) {
    $a = r\acct((int) $uid);
    $res = (!$a or $a->id == $mya->id or ($restrict and !$a->ok)) ? t('That account is not one you can %intent.', compact('intent')) : $a;
  } else $res = be\identify($q, $mya, 'self-tx', $restrict);

  if (is_string($res)) return exitJson(['ok' => FALSE, 'message' => plainMsg(tr($res))], X_OK);
  if (is_array($res)) return whoWhich(array_map(function ($uid, $nm) {return (object) compact('uid', 'nm');}, array_keys($res), $res));
  $selling = array_values(array_filter(array_map('trim', explode("\n", $res->selling ?: ''))));
  $paying = ($intent == 'pay');
  if (txCats($paying)) { // as suggestTxDesc
    $purpose = trim($purpose) ?: r\suggestDesc($mya->id, $res->id, $paying);
    $cat = (int) r\bestCat(ray('myid otherId desc type channel paying', $mya->id, $res->id, $purpose, E_PRIME, TX_WEB, $paying)) ?: NULL;
    $suggest = compact('purpose', 'cat');
  }
  return exitJson(['ok' => TRUE, 'uid' => (int) $res->id, 'name' => $res->fullName, 'selling' => $selling] + ($suggest ?? []), X_OK);
}

/**
 * Reply with the accounts to choose from ($rows: objects with uid and nm, the name as identify shows it).
 */
function whoWhich($rows) {
  $which = array_map(function ($r) {return ['uid' => (int) $r->uid, 'name' => $r->nm];}, $rows);
  return exitJson(['ok' => TRUE, 'which' => $which], X_OK);
}
