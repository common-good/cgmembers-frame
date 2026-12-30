<?php

use Phinx\Migration\AbstractMigration;
use Phinx\Db\Adapter\MysqlAdapter as phx;

require_once __DIR__ . '/util.inc';

class TinChecks extends AbstractMigration {
  public function change() {
    $t = $this->table('tin_checks', ray('id primary_key comment', FALSE, 'uid', 'IRS TIN Matching checks waiting for an answer, owned by the node app (cgpay)'));
    $t->addColumn('uid', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'record ID of the member'));
    $t->addColumn('pair', 'text', ray('null comment', FALSE, 'the SSN and legal name to check, S-encrypted (removed with the row once the IRS answers)'));
    $t->addColumn('how', 'enum', ray('values comment', ray('signup retype backfill'), 'where the check came from'));
    $t->addColumn('status', 'enum', ray('values default comment', ray('wait bulk'), 'wait', 'wait: for the TIN Matching API; bulk: in a bulk file, for its result'));
    $t->addColumn('tries', 'integer', ray('length null default comment', phx::INT_TINY, FALSE, '0', 'requests the IRS did not answer'));
    $t->addColumn('nextAt', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'date/time to try next'));
    $t->addColumn('created', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'date/time queued'));
    $t->addIndex(['status', 'nextAt']);
    $t->create();

    $t = $this->table('tin_log', ray('id comment', TRUE, 'what node sent to the IRS (keyed hashes only, never an SSN) and the IRS messages it has seen'));
    $t->addColumn('kind', 'enum', ray('values comment', ray('sent sor'), 'sent: a name/SSN pair sent for matching; sor: a message seen in the IRS Secure Object Repository'));
    $t->addColumn('hash', 'string', ray('length null comment', 64, FALSE, 'keyed hash of the name/SSN pair, or of the SOR message ID'));
    $t->addColumn('tinHash', 'string', ray('length null comment', 64, TRUE, 'keyed hash of the SSN alone (to cap sends of one SSN)'));
    $t->addColumn('uid', 'integer', ray('length null comment', phx::INT_BIG, TRUE, 'record ID of the member'));
    $t->addColumn('code', 'integer', ray('length null comment', phx::INT_TINY, TRUE, 'the IRS answer (0-8), empty while unanswered'));
    $t->addColumn('created', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'date/time sent or seen'));
    $t->addIndex(['hash']);
    $t->addIndex(['tinHash', 'created']);
    $t->addIndex(['uid', 'created']);
    $t->create();
  }

}
