<?php

use Phinx\Migration\AbstractMigration;
use Phinx\Db\Adapter\MysqlAdapter as phx;

require_once __DIR__ . '/util.inc';

class StatsFixes extends AbstractMigration {
  public function up() {
    $this->execute('DELETE s FROM r_stats s JOIN r_stats s0 ON s0.ctty=s.ctty AND s0.created=s.created AND s0.id<s.id'); // keep the first of any duplicates
    $this->table('r_stats')
      ->addColumn('aCos', 'integer', ray('length default null after comment', phx::INT_MEDIUM, 0, FALSE, 'aAccts', 'number of active company accounts'))
      ->addColumn('gifts', 'decimal', ray('precision scale default null after comment', 11, 2, 0, FALSE, 'basket', 'gifts received by Common Good in the past 30 days'))
      ->addIndex(['ctty', 'created'], ray('unique name', TRUE, 'cttyCreated'))
      ->update();
    $this->execute("ALTER TABLE r_stats CHANGE payees payees DECIMAL(11,2) NOT NULL DEFAULT 0 COMMENT 'average number of payees per paying account in the recent past'");
  }

  public function down() {
    $this->table('r_stats')->removeIndexByName('cttyCreated')->removeColumn('aCos')->removeColumn('gifts')->update();
  }
}
