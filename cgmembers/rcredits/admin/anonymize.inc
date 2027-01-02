<?php
namespace CG\Admin;
use CG as r;
use CG\DB as db;
use CG\Util as u;
use CG\Testing as t;

/**
 * @file
 * Replace all personal data in a copy of the production database, so it can be used on the staging site or by a developer.
 * Everything is changed unless it is listed here as safe: a table in no list is emptied, and a text field of a listed table that has no
 * rule is blanked. When a migration adds a table or a text field, add it here (the "anonymize" feature fails until you do).
 * Encrypted values are never read, only replaced, so this needs no encryption keys but the server's own.
 * Kept: amounts, dates, balances, account numbers, who paid whom, administrators' permissions, and the names and places of communities.
 * To run it: anonymize.php in this folder.
 */

const ANON_EMPTY = 'app_codes app_migrations app_tokens cache cache_bootstrap cache_form cache_menu changes cu_folders cu_lists cu_members cu_spaces '
  . 'cu_tasks cu_times device_trust flood messages queue r_bad r_boxes r_do r_honors r_invites r_ips r_near r_notices r_sealed_ballots r_tous reset_codes semaphore '
  . 'sessions signin_codes staff_alerts test tin_checks tin_log tx_bads u_photo u_track x_company x_photo x_relations x_shout x_txs2 x_users '
  . 'legacy_r_coupated legacy_r_coupons legacy_r_recurs legacy_r_txs legacy_signup legacy_x_invoices legacy_x_txs'; // tables to empty (so is any table in no list)
const ANON_SAFE = 'block menu_links menu_router ofac phinxlog post_cats r_areas r_banks r_countries r_criteria r_industries r_regions r_states r_stats '
  . 'r_transit registry registry_file system tx_cats zip3 zips'; // reference and system tables, with nothing about any member
const ANON_FLDS = [ // rules for the text fields of all other tables: keep, blank, words (made-up text), purpose (a made-up purpose), made (see the functions below)
  'admins' => 'vKeyE:blank',
  'grants' => 'fund:words driveFileId:blank ckNum:blank',
  'people' => 'displayName:blank fullName:made street:blank address:made city:made zip:made phone:made email:made geoFail:blank notes:blank notices:keep health:blank source:blank stripeCid:blank',
  'posts' => 'item:words details:words',
  'r_ballots' => '',
  'r_events' => 'type:keep event:words details:words',
  'r_investments' => 'investment:words types:keep terms:words character:words',
  'r_options' => 'text:words detail:words',
  'r_pairs' => '',
  'r_proposals' => 'project:words overview:words categories:blank purpose:words systemic:words where:blank how:words budget:blank contingency:words '
    . 'qualifications:words evaluation:words name:blank contact:blank phone:blank email:blank sponsor:blank',
  'r_proxies' => '',
  'r_questions' => 'text:words detail:words linkDiscussion:blank type:keep units:keep optOrder:keep result:blank',
  'r_ratings' => 'comment:blank',
  'r_shares' => '',
  'r_stakes' => '',
  'r_usd2' => 'type:keep memo:blank',
  'r_user_industries' => '',
  'r_votes' => 'text:blank',
  'tx_disputes_all' => 'reason:words',
  'tx_entries_all' => 'description:purpose relType:keep',
  'tx_hdrs_all' => '',
  'tx_requests_all' => 'purpose:purpose data:blank',
  'tx_rules' => 'purpose:purpose',
  'tx_timed' => 'purpose:purpose stripeId:blank',
  'txs2' => 'bankAccount:made',
  'u_company' => 'contact:made contactTitle:blank website:made description:words shortDesc:words selling:words zips:made giftThanks:words mission:words activities:words logo:blank',
  'u_focuses' => 'project:words',
  'u_groupies' => '',
  'u_groups' => 'name:words',
  'u_relations' => 'code:blank data:blank',
  'u_shout' => 'org:words title:blank website:blank quote:words',
  'users' => 'name:made pass:made email:made data:made changes:blank secure:made vsecure:made fullName:made phone:made city:made zip:made notes:blank '
    . 'signedBy:made stats:keep notices:keep lastip:blank special:blank source:blank',
  'variable' => 'name:keep value:made',
];

const ANON_VARS = 'cgf_uid last_cron_end last_cron_start menuSig menu_expanded menu_masks riskThresholds up version'; // site settings to keep (the rest may be keys or names)
const ANON_DATA = 'closing fundBy fyEnd giftCoupons giftPot isSavings moves pinThreshold tenure wentNeg zapped achMin'; // numbers to keep in a user's data field
const ANON_STEPS = 'task stepsDone stepsLeft'; // lists of signup steps to keep there
const ANON_PASS = 'k'; // everyone's new password, except administrators' on an online server (see anonAdminPass)
const ANON_ACCT = 'USkk211870281'; // start of every bank account number (as in T_BANK_ACCT)
const ANON_PURPOSES = "'groceries','lunch','hardware','books','repairs','consulting','rent','garden supplies','firewood','childcare','a class','farm share'";
const ANON_WORDS = "'A sample text for testing','Neighbors helping neighbors','Fresh food for everyone','A place to meet and learn','Tools to share','Better roads and paths','Music for all ages','Clean water project'";
const ANON_FIXED = '^(donation|donation for printed statements|roundup donation|crumbs donation: [0-9.]+% of past month receipts|gift|grant|loan|loan repayment|investment'
  . '|store credit|food donation|purchase|fs fee adjust|fiscal sponsorship fee \\([0-9.]+%\\))$'; // purposes the program itself writes, which name nobody

/** Say whether this is the staging site (both its config and the folder it is installed in must say so). */
function onStaging() {
  global $testOnline;
  return test() ? nn($testOnline) === 'staging' : (isSTAGE and SERVER_ENV === 'staging');
}

/** Say whether this server's data may be anonymized: only staging and a developer's own database. */
function mayAnonymize() {
  $devCli = (!test() and drupal_is_cli() and SERVER_ENV === '' and isDEV); // (a command line has no address to say it is local)
  return (onStaging() or $devCli or mayReset());
}

/**
 * Return the new password for administrators. They keep their permissions, so on an online server it must not be one that anyone can
 * read here: it is testAdminPass in the site's own config, as for the standard test administrator (see adminLogin).
 */
function anonAdminPass() {
  global $testAdminLogin; // (tests only) as the config would give it
  return (test() ? ($testAdminLogin[0] ?? '') : TEST_ADMIN_PASS) ?: (onStaging() ? '' : ANON_PASS);
}

/** Say whether the account is an administrator. */
function anonIsAdmin($uid, $flags) {return ($uid == UID_SUPER or u\getBit($flags, 'admin') or db\exists('admins', compact('uid')));}

/**
 * Anonymize the whole database, then check it. The site stays down until the check finds nothing (see r\up).
 * @param callable $say: function to call with each line of progress
 * @return a list of problems (empty if all is well)
 */
function anonymize($say = NULL) {
  if (!mayAnonymize()) return [t('Only the staging site or a developer\'s own database may be anonymized.')];
  if (!anonAdminPass()) return [t('Set testAdminPass in this site\'s config first: administrators keep their permissions, so they need a private password.')];
  if (!$say) $say = function ($s) {};
  \set_time_limit(0);
  r\up(FALSE);

  $names = array_merge(db\col('fullName', 'users', 'uid>:UID_CANON9 AND uid<>:CGID'), db\col('fullName', 'people', '1')); // remember these, for the check
  foreach ($names as $nm) anonName(FALSE, $nm);
  $txt = anonTextFlds();
  foreach (anonTables() as $tnm) if (anonEmpties($tnm)) {
    $say("empty $tnm" . (in($tnm, ANON_EMPTY) ? '' : ' (not in any list)'));
    anonQ("TRUNCATE `$tnm`");
  } elseif (!in($tnm, ANON_SAFE)) {
    $say("change $tnm");
    anonTable($tnm, $txt[$tnm] ?? []);
  }
  anonQ('DELETE FROM variable WHERE name NOT IN (:vars)', ['vars' => ray(ANON_VARS)]);

  $say('change companies');
  anonQ("UPDATE u_company SET contact=NULL, website=IF(IFNULL(website,'')='', NULL, CONCAT('https://co', ABS(uid), '.example.com')), zips=IF(uid<0, zips, NULL), "
    . 'gross=0, employees=0, founded=IF(founded IS NULL, NULL, UNIX_TIMESTAMP(:from)+FLOOR(RAND()*:DAY_SECS*18000))', ['from' => '1975-01-01']);
  anonQ("UPDATE txs2 SET bankAccount=CONCAT(:acct, LPAD(MOD(ABS(IFNULL(pid, payee)), 10000000000), 10, '0')) WHERE bankAccount IS NOT NULL", ['acct' => ANON_ACCT]);
  $say('change accounts');
  anonUsers();
  $say('change people');
  anonPeople();

  \cache_clear_all('variables', 'cache_bootstrap');
  r\Acct::_clear();
  $say('check');
  if (!$errs = anonProblems($names)) r\up(TRUE);
  return $errs;
}

function randDigits($digits = 10) {return u\randomString($digits, 'digits');}
function wordName($len = 1) {return ucwords(u\randPass($len));}

/** Do a query that must not fail: going on without it would leave real data. */
function anonQ($sql, $subs = []) {
  if (!$res = db\q($sql, $subs)) u\FAIL('anonymizing failed: ' . $GLOBALS['dbERR']);
  return $res;
}

/** Return the names of all tables (not views). While testing, leave out the table of test results. */
function anonTables() {
  return db\q("SELECT table_name AS nm FROM information_schema.tables WHERE table_schema=DATABASE() AND table_type='BASE TABLE' AND table_name<>:skip ORDER BY nm", ['skip' => test() ? 'test' : ''])->fetchCol();
}

/** Say whether the table gets emptied. */
function anonEmpties($tnm) {return !(in($tnm, ANON_SAFE) or isset(ANON_FLDS[$tnm]));}

/** Return the rules for the table's text fields, by field name. */
function anonRules($tnm) {
  foreach (array_filter(explode(' ', ANON_FLDS[$tnm] ?? '')) as $one) {
    list ($k, $rule) = explode(':', $one);
    $res[$k] = $rule;
  }
  return $res ?? [];
}

/**
 * Return the text (or binary) fields of every table, by table: an assoc of field => whether it can be NULL.
 */
function anonTextFlds() {
  $q = db\q("SELECT table_name AS tnm, column_name AS fld, is_nullable AS nul FROM information_schema.columns WHERE table_schema=DATABASE()
    AND (data_type LIKE '%char' OR data_type LIKE '%text' OR data_type LIKE '%blob' OR data_type LIKE '%binary' OR data_type='json')");
  while ($row = $q->fetchAssoc()) $res[$row['tnm']][$row['fld']] = ($row['nul'] == 'YES');
  return $res;
}

/**
 * Return the tables and text fields (as table.field) that are in no list, so a developer has not said how to treat them.
 */
function anonUnlisted() {
  $res = [];
  $txt = anonTextFlds();
  foreach (anonTables() as $tnm) {
    if (in($tnm, ANON_EMPTY . ' ' . ANON_SAFE)) continue;
    if (!isset(ANON_FLDS[$tnm])) $res[] = $tnm; else foreach ($txt[$tnm] ?? [] as $k => $zot) if (!isset(anonRules($tnm)[$k])) $res[] = "$tnm.$k";
  }
  return $res;
}

/**
 * Apply the rules to the table's text fields. A field with no rule is blanked.
 */
function anonTable($tnm, $flds) {
  $rules = anonRules($tnm);
  $key = db\q("SELECT column_name AS k FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name=:tnm ORDER BY column_key<>'PRI', ordinal_position LIMIT 1", compact('tnm'))->fetchField();
  if ($tnm == 'tx_entries_all') $key = 'xid'; // both sides of a transaction get the same purpose

  foreach ($flds as $k => $canNull) {
    $rule = $rules[$k] ?? 'blank';
    if (in($rule, 'keep made')) continue;
    if ($rule == 'blank') $sets[] = "`$k`=" . ($canNull ? 'NULL' : "''"); else {
      $list = $rule == 'words' ? ANON_WORDS : ANON_PURPOSES;
      $new = "ELT(1+MOD(ABS(`$key`), " . (substr_count($list, "','") + 1) . "), $list)";
      if ($rule == 'words') $new = "CONCAT($new, ' ', ABS(`$key`))";
      $sets[] = "`$k`=IF(IFNULL(`$k`,'')=''" . ($rule == 'purpose' ? " OR `$k` REGEXP '" . addslashes(ANON_FIXED) . "'" : '') . ", `$k`, $new)";
    }
  }
  if (!empty($sets)) anonNoTrigger($tnm, function () use ($tnm, $sets) {anonQ("UPDATE `$tnm` SET " . join(', ', $sets));});
}

/**
 * Do something to a table without its update triggers, then put them back. Transaction entries have one that adjusts the account's
 * balance, which would take most of an hour for all entries. Changing only text affects no balance.
 */
function anonNoTrigger($tnm, $func) {
  $q = db\q("SELECT trigger_name AS nm, action_timing AS tm, action_statement AS act FROM information_schema.triggers
    WHERE trigger_schema=DATABASE() AND event_object_table=:tnm AND event_manipulation='UPDATE'", compact('tnm'));
  $rows = $q->fetchAll();
  foreach ($rows as $row) anonQ("DROP TRIGGER `$row->nm`");
  try {$func();} finally {
    foreach ($rows as $row) anonQ("CREATE TRIGGER `$row->nm` $row->tm UPDATE ON `$tnm` FOR EACH ROW $row->act");
  }
}

/**
 * Give every account made-up personal data. Communities, Common Good and its internal accounts keep their names and places, which are public.
 * Common Good and the accounts it owns keep its own legal name and tax ID.
 */
function anonUsers() {
  list ($pass, $adminPass) = [r\passHash(ANON_PASS), r\passHash(anonAdminPass())]; // the same hash for all, since hashing is slow on purpose
  $catUids = r\catUids();
  $flds = 'uid jid name fullName flags risks city state zip country created activated signedBy email phone data latitude longitude';

  foreach (db\col('uid', 'users', '1') as $uid) {
    extract(db\get(strtr($flds, ' ', ','), 'users', compact('uid')));
    $co = u\getBit($flags, 'co');
    $ours = ($uid <= UID_CANON9 or $uid == CGID); // a community or one of CG's own accounts
    $old = @unserialize((string) $data, ['allowed_classes' => FALSE]) ?: [];
    $data = array_filter(just(ANON_DATA, $old), 'is_numeric');
    $data += array_filter(just(ANON_STEPS, $old), function ($v) {return is_string($v) and preg_match('/^[\w ,]*$/', $v);});
    $address = NULL;
    if (!$ours) {
      list ($fullName, $name) = anonName($co);
      list ($zip, $city, $latitude, $longitude) = anonPlace($zip, $city);
      $address = mt_rand(1, 9999) . ' ' . wordName() . ' St.';
    }
    $legalName = in($uid, $catUids) ? CGF_LEGALNAME : $fullName;
    $data += compact(ray('legalName')) + ['shortName' => explode(' ', $fullName)[0]];
    $email = $email ? "$name@example.com" : NULL;
    if ($ours and $uid <= 0) $email = $email ? 'community' . abs($uid) . '@example.com' : NULL;
    $phone = $phone ? anonPhone() : NULL;
    if ($uid == CGID) list ($address, $phone) = [CGF_ADDRESS, u\fmtPhone(CGF_PHONE, '+n')];

    $secure = ['cardCode' => r\cardCode(), 'cardCode2' => r\cardCode(), 'emailCode' => r\cardCode(), 'pin' => randDigits(4)];
    $vsecure = [];
    if ($address) $secure += ['address' => $address, 'postalAddr' => "$address, $city, " . r\realState($state, $country) . " $zip"];
    if ($activated and !$ours or $uid == CGID) $vsecure['federalId'] = in($uid, $catUids) ? CGF_EIN : ('9' . randDigits(8));
    if (!$ours and !$co) {
      $yob = date('Y') - (u\getBit($flags, 'underage') ? mt_rand(8, 15) : mt_rand(20, 90));
      $secure += compact('yob');
      $vsecure['dob'] = mktime(0, 0, 0, mt_rand(1, 12), mt_rand(1, 28), $yob);
    }
    if (u\getBit($risks, K_HASBANK) and !($jid and $jid < $uid)) { // (a joint account's bank account is in the older account)
      $vsecure['bankAccount'] = $acct = ANON_ACCT . sprintf('%010d', abs($uid) % 10000000000);
      $secure['last4bank'] = substr($acct, -4);
    }
    foreach ($vsecure as $k => $v) $vsecure[$k] = u\cry('V', $v);

    u\setBit($flags, 'mfa', FALSE); // no server but production can deliver the codes
    $ok = db\update('users', [
      'pass' => anonIsAdmin($uid, $flags) ? $adminPass : ((!$co and $uid > UID_CANON9) ? $pass : NULL),
      'email' => $email ? u\cry('P', $email) : NULL,
      'phone' => $phone ? u\cry('P', $phone) : NULL,
      'signedBy' => $signedBy ? $fullName : NULL,
      'data' => serialize($data),
      'secure' => u\cry('S', serialize($secure)),
      'vsecure' => $vsecure ? u\cry('S', serialize($vsecure)) : NULL,
    ] + compact(ray('uid name fullName flags city zip latitude longitude')), 'uid');
    if (!$ok) u\FAIL("anonymizing failed: account $uid");
  }
  anonQ("UPDATE u_company c JOIN users u USING (uid) SET c.contact=CONCAT('Contact for ', u.fullName) WHERE u.uid>:UID_CANON9 AND u.uid<>:CGID");
}

/**
 * Give everyone in the people table (nonmembers, mostly) made-up personal data.
 */
function anonPeople() {
  foreach (db\col('pid', 'people', '1') as $pid) {
    extract(db\get('address,city,zip,email,phone', 'people', compact('pid')));
    list ($fullName, $name) = anonName();
    list ($zip, $city, $latitude, $longitude) = anonPlace($zip, $city);
    $address = $address ? (mt_rand(1, 9999) . ' ' . wordName() . ' St.') : NULL;
    $email = $email ? "p$name@example.com" : NULL;
    $phone = $phone ? anonPhone() : NULL;
    if (!db\update('people', compact(ray('pid fullName address city zip latitude longitude email phone')), 'pid')) u\FAIL("anonymizing failed: person $pid");
  }
}

/**
 * Return a made-up full name nobody has, and the short name that goes with it.
 * @param bool $co: whether it is for a company
 * @param string $real: (instead) just remember this real name, so nobody gets it
 */
function anonName($co = FALSE, $real = '') {
  static $used = [];
  if ($real) return $used[u\shortName($real)] = 1;
  do {
    list ($w1, $w2) = [wordName(), wordName()];
    $name = u\shortName($fullName = $co ? "$w1 $w2 Co" : "$w1 $w2");
  } while (array_filter([$name, u\shortName("$w1 $w2"), u\shortName("$w2 Co")], function ($nm) use ($used) {return isset($used[$nm]);})); // (nor may it contain one)
  $used[$name] = 1;
  return [$fullName, $name];
}

/** Return a made-up phone number that is nobody's (area code 700 belongs to no place). */
function anonPhone() {return '+1700' . mt_rand(2, 9) . randDigits(6);}

/**
 * Return a random zip code that starts with the same three digits, so the account stays in its area, and the city and position to go with it.
 * @param string $zip: the real zip code, if any
 * @param string $city: the real city, if any
 * @return [zip, city, latitude, longitude] (a zip code not in our table is cut to three characters)
 */
function anonPlace($zip, $city) {
  static $zips;
  if (!isset($zips)) {
    $zips = [];
    foreach (db\rows("LPAD(zip,5,'0') AS zip, primary_city AS city, latitude, longitude", 'zips', "type='STANDARD' AND decommissioned=0") as $row) $zips[substr($row->zip, 0, 3)][] = $row;
  }
  $ray = $zips[$zip3 = substr((string) $zip, 0, 3)] ?? [];
  if (!$ray) return [$zip ? $zip3 : NULL, $city ? wordName() : NULL, 41 + mt_rand(0, 30000) / 10000, -70 - mt_rand(0, 30000) / 10000]; // in or near Massachusetts
  $one = $ray[array_rand($ray)];
  return [$one->zip, $one->city, $one->latitude + mt_rand(-200, 200) / 10000, $one->longitude + mt_rand(-200, 200) / 10000];
}

/**
 * Check that nothing personal is left.
 * @param array $names: the real names, from before
 * @return a list of problems, naming the tables and fields (and one real name found in each)
 */
function anonProblems($names) {
  $errs = [];
  $has = function ($all, $nm) {return (strpos($all, $nm) !== FALSE and preg_match('/(?<!\w)' . preg_quote($nm, '/') . '(?!\w)/', $all));};
  $public = mb_strtolower(join("\n", array_merge([CGF_LEGALNAME], db\col('fullName', 'users', 'uid<=:UID_CANON9 OR uid=:CGID')))); // names we keep (see anonUsers)
  $names = array_filter(array_unique(array_map('mb_strtolower', array_filter($names))), function ($nm) use ($has, $public) {
    return strlen($nm) > 7 and strpos($nm, ' ') and !$has($public, $nm); // shorter ones could be ordinary words
  });
  $txt = anonTextFlds();
  foreach (anonTables() as $tnm) {
    if (in($tnm, ANON_SAFE)) continue;
    if (anonEmpties($tnm)) {if (db\exists("`$tnm`")) $errs[] = "$tnm is not empty"; continue;}
    foreach ($txt[$tnm] ?? [] as $k => $zot) {
      if (in($k, 'secure vsecure pass bankAccount')) continue; // encrypted: checked below
      $where = $tnm == 'users' ? 'uid>:UID_CANON9' : '1';
      $all = mb_strtolower(join("\n", array_filter(db\q("SELECT DISTINCT `$k` AS v FROM `$tnm` WHERE $where")->fetchCol(), 'strlen')));
      if (preg_match('/@(?!example\.com)[\w\-]+\.\w/', $all)) $errs[] = "$tnm.$k has a real email address";
      foreach ($names as $nm) if ($has($all, $nm)) {$errs[] = "$tnm.$k has a real name ($nm)"; break;}
    }
  }
  $hashes = array_values(array_filter(db\q('SELECT DISTINCT pass FROM users')->fetchCol()));
  foreach ($hashes as $one) if (!r\passOk(ANON_PASS, $one) and !r\passOk(anonAdminPass(), $one)) {$errs[] = 'users.pass has a real password'; break;}
  foreach (db\rows('uid, email, secure, vsecure', 'users', '1') as $row) try {
    if ($row->email and !preg_match('/@example\.com$/', u\decry('P', $row->email))) $errs[] = "users.email of $row->uid is real";
    foreach (ray('secure vsecure') as $k) if ($row->$k and !unserialize(u\decry('S', $row->$k))) $errs[] = "users.$k of $row->uid is unreadable";
  } catch (\BadCry $e) {$errs[] = "users: encrypted data of $row->uid is not ours";}
  if ($n = db\count('txs2', 'bankAccount IS NOT NULL AND bankAccount NOT LIKE :acct', ['acct' => ANON_ACCT . '%'])) $errs[] = "txs2.bankAccount: $n real";
  if ($n = db\count('admins', 'vKeyE IS NOT NULL')) $errs[] = "admins.vKeyE: $n real";
  return $errs;
}
