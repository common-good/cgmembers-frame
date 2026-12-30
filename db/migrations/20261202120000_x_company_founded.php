<?php

use Phinx\Migration\AbstractMigration;
use Phinx\Db\Adapter\MysqlAdapter as phx;

require_once __DIR__ . '/util.inc';

class XCompanyFounded extends AbstractMigration {
  public function up() {
    // u_company.founded became BIGINT in 20211108030520_simpler_signup but x_company did not, so deleting a company founded before 1902 failed
    $this->execute("ALTER TABLE `x_company` CHANGE `founded` `founded` BIGINT NULL DEFAULT NULL COMMENT 'date the company was founded';");
  }
}
