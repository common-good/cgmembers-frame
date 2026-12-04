<?php

use Phinx\Migration\AbstractMigration;
use Phinx\Db\Adapter\MysqlAdapter as phx;

require_once __DIR__ . '/util.inc';

class DeviceTrust extends AbstractMigration {
  public function change() {
    $t = $this->table('device_trust', ray('id comment', TRUE, 'browsers a member trusts (they skip the emailed passcode at sign-in); only a hash of each browser key is kept'));

    $t->addColumn('uid', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'record ID of the member who trusts the browser'));
    $t->addColumn('deviceHash', 'string', ray('length null comment', 64, FALSE, 'sha256 of the random key the browser keeps in a cookie'));
    $t->addColumn('created', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'date/time the member chose to trust the browser'));

    $t->addIndex(['uid', 'deviceHash'], ['unique' => TRUE]);

    $t->create();
  }

}
