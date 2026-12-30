<?php
namespace CG\Web;
use CG as r;
use CG\Db as db;

/**
 * @file
 * Grantor autocomplete helpers. The server-to-server endpoint that used them is node's now (it reads the people and grants
 * tables itself); what stays here is grantorAutocompleteRows() for the admin ajax `suggestGrantor` op (forms/ajax.inc) and
 * cgpaySharedSecretOk(), which forms/cgpay/fundersexport.inc loads from here.
 */

/**
 * Verify the shared-secret header used by all /cgpay/* server-to-server endpoints.
 */
function cgpaySharedSecretOk() {
  $expected = CGPAY_SSO_SECRET;
  $provided = nni($_SERVER, 'HTTP_X_CG_INTERNAL_TOKEN');
  return !empty($expected) && !empty($provided) && hash_equals($expected, $provided);
}

/**
 * Autocomplete-shaped rows: matching people who have ever been a grantor,
 * with prior donors to $sponseeUid promoted to the top.
 * Used by the admin ajax `suggestGrantor` op in forms/ajax.inc (node has its own copy of this query for the cgpay grants form).
 *
 * @param int    $sponseeUid  Used only for ORDER BY (prior-donor-to-this-sponsee ranks first).
 * @param string $q           Query string, >= 2 chars (caller enforces).
 * @param int    $limit       Max rows to return (caller-bounded).
 * @return array              List of [pid, fullName, email, phone, address, city, state, zip].
 */
function grantorAutocompleteRows($sponseeUid, $q, $limit = 20) {
  $sponseeUid = (int) $sponseeUid;
  $limit = max(1, min(50, (int) $limit));
  $like = '%' . $q . '%';

  // Filter: anyone who has ever been a grantor (has a row in grants). Strict
  // superset of "prior donor to this sponsee" — ORDER BY promotes matches for
  // the current sponsee first.
  $sql = "SELECT p.pid, p.fullName, p.email, p.phone, p.address, p.city, p.state, p.zip
          FROM people p
          WHERE p.fullName LIKE :like
          AND p.pid IN (SELECT DISTINCT pid FROM grants WHERE pid IS NOT NULL)
          ORDER BY
            CASE WHEN p.pid IN (SELECT DISTINCT pid FROM grants WHERE uid = :uid AND pid IS NOT NULL) THEN 0 ELSE 1 END,
            p.fullName
          LIMIT $limit";
  $rows = db\q($sql, ['like' => $like, 'uid' => $sponseeUid])->fetchAll(\PDO::FETCH_ASSOC);

  return array_map(function($r) {
    return [
      'pid'      => (int) $r['pid'],
      'fullName' => (string) $r['fullName'],
      'email'    => (string) ($r['email']   ?? ''),
      'phone'    => (string) ($r['phone']   ?? ''),
      'address'  => (string) ($r['address'] ?? ''),
      'city'     => (string) ($r['city']    ?? ''),
      'state'    => $r['state'] !== null ? (int) $r['state'] : null,
      'zip'      => (string) ($r['zip']     ?? ''),
    ];
  }, $rows);
}
