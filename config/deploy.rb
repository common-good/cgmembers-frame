require 'capistrano/console'
set :application, "cgmembers-frame"
set :repo_url, 'https://github.com/common-good/cgmembers-frame.git'
set :local_user, ENV['USER'] || ENV['USERNAME'] || `whoami`.chomp # shows (in the logs) who did the deployment
stage0 = fetch(:stage).to_s   # whatever was typed after `cap`
set :stage, (stage = stage0.chomp("-standby"))
raise "No cg setup for stage '#{stage}'" unless %w[test dev staging demo beta main].include?(stage)
subdomain = stage0.include?("-standby") ? "standby" : stage 

case stage   # whatever was typed after `cap`
when "test"
  ask :branch, `git rev-parse --abbrev-ref HEAD`.chomp # defaults to current checked-out branch
when "dev"
  set :branch, "develop"
when "staging"
  ask :branch, "main"
when "main", "beta", "demo"
  if ENV["CAP_MAIN"] # set by cap3.sh, which deploys main only
    set :branch, "main"
  else
    ask :branch, "main"   # ask temporarily while getting set up
  end
end

# The SSH port comes from your ~/.ssh/config (Host *.commongood.earth); ask William for it.
server "#{subdomain}.commongood.earth", roles: %w{app db web}, user: stage
set :deploy_to, "/home/#{stage}/cg" # defaults to /var/www/my_app_name
set :pty, true # defaults to false
set :tmp_dir, "/home/#{stage}/tmp"

append :linked_files, "config/config.json"
append :linked_files, "config/phinx.json"
append :linked_dirs, "cgLogs", "cgPhotoTemp", "msgs", "vendor"

set :keep_releases, 5 # defaults to 5

set :ssh_options, {
  # verify_host_key: :secure # Uncomment to require manually verifying the host key before first deploy.
  # keys: ENV['CG_DEPLOY_KEY'] ? [ENV['CG_DEPLOY_KEY']] : nil,  # nil if unset → Capistrano falls back to default discovery
  forward_agent: false,
  auth_methods: %w(publickey),
  user: stage
}

# Admin-signin bootstrap files (§17) — test only. Requires shared/misc to be
# populated once (see §17's updated first step); this copies it into every
# fresh release automatically from then on. Doesn't replace §17's manual
# cleanup step (rm -rf .../misc, disable admin) after each redeploy — this
# only automates re-exposing it, not removing it again.
namespace :deploy do
  desc 'Copy admin bootstrap keys into place (test only, if shared/misc exists)'
  task :copy_admin_keys do
    on roles(:app) do
      if fetch(:stage).to_s == "test" && test("[ -d #{shared_path}/misc ]")
        execute :cp, "-r", shared_path.join("misc").to_s, release_path.join("cgmembers/rcredits").to_s
      end
    end
  end
  after 'deploy:updated', 'deploy:copy_admin_keys'

  desc 'Link the stage\'s own config-local.json into the release, if it has one (its keys replace those of config.json, see configRead in defs.inc)'
  task :link_local_config do
    on roles(:app) do
      f = shared_path.join("config-local.json")
      execute :ln, "-s", f.to_s, release_path.join("config-local.json").to_s if test("[ -f #{f} ]")
    end
  end
  after 'deploy:updated', 'deploy:link_local_config'

  desc 'Stop the app websocket switchboard (if it left a pid file); cron restarts it from the new release, not one a deploy will delete'
  task :restart_switchboard do
    on roles(:app) do
      pid = shared_path.join("cgLogs/Socket/switchboard.pid")
      if test("[ -f #{pid} ]")
        execute "kill $(cat #{pid}) 2>/dev/null; rm -f #{pid}", raise_on_non_zero_exit: false # cron starts the new one within 5 minutes
      end
    end
  end

  desc 'Hit the site (rebuilds the menu if it changed) and warn if the /cgpay routes are missing'
  task :check_menu do
    on roles(:app) do
      url = "https://#{subdomain == 'main' ? 'members' : subdomain}.commongood.earth" # main. only redirects to members.
      execute :curl, "-s -o /dev/null -m 60 #{url}/", raise_on_non_zero_exit: false
      code = capture(:curl, "-s -o /dev/null -m 30 -w '%{http_code}' -X POST #{url}/cgpay/whoami", raise_on_non_zero_exit: false).to_s.strip
      warn "WARNING: #{url}/cgpay/whoami returned #{code}, expected 401. The menu may be stale (try /sadmin/util/reset-menu)." unless code == "401"
    end
  end
end

after 'deploy:published', 'restarter:restart_nginx'
after 'deploy:published', 'restarter:restart_php_fpm'
after 'restarter:restart_php_fpm', 'deploy:check_menu'
after 'deploy:published', 'deploy:restart_switchboard'

# ask :branch, `git rev-parse --abbrev-ref HEAD`.chomp # defaults to develop (main branch is main)
# set :format, :airbrussh # defaults to :airbrussh
# set :default_env, { path: "/opt/ruby/bin:$PATH" } # defaults to {}
# set :local_user, -> { `git config user.name`.chomp } # defaults to ENV['USER']
# SSHKit.config.umask = '002' # Locals - this one sets the umask for the deployment

# You can configure the Airbrussh format using :format_options. These are the defaults:
# set :format_options, command_output: true, log_file: "log/capistrano.log", color: :auto, truncate: :auto
