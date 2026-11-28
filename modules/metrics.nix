{ listenAddress, lanInterface, metricsPort, icecastStatusUrl ? "http://127.0.0.1:8000/status-json.xsl" }:
{ config, ... }:
{
	services.prometheus = {
		enable = true;

		listenAddress = "127.0.0.1";
		port = 9090;
		retentionTime = "90d";

		# Levels move faster than the usual minute-scale metric, and there is
		# only a handful of series to keep.
		globalConfig.scrape_interval = "5s";

		scrapeConfigs = [
			{
				job_name = "stream-generator";
				static_configs = [{ targets = [ "127.0.0.1:${toString metricsPort}" ]; }];
			}
			{
				job_name = "icecast";
				metrics_path = "/probe";
				params = {
					module = [ "icecast" ];
					target = [ icecastStatusUrl ];
				};
				static_configs = [{ targets = [ "127.0.0.1:7979" ]; }];
			}
		];

		exporters.json = {
			enable = true;
			listenAddress = "127.0.0.1";
			port = 7979;
			# The nixpkgs module shell quotes this path, which stringifies it
			# without copying it, so the copy into the store happens here.
			configFile = "${./icecast-exporter.yml}";
		};
	};

	services.grafana = {
		enable = true;

		settings = {
			server = {
				http_addr = listenAddress;
				http_port = 3000;
				root_url = "http://${listenAddress}:3000/";
			};

			analytics = {
				reporting_enabled = false;
				check_for_updates = false;
			};

			# Nothing in this database needs protecting, but the key has no
			# default and a public repo is no place for one, so the host makes
			# its own below.
			security.secret_key = "$__file{${config.services.grafana.dataDir}/secret_key}";

			# The dashboards are provisioned and nobody edits them here, so the
			# studio gets read only access and there is no password to keep.
			"auth.anonymous" = {
				enabled = true;
				org_role = "Viewer";
			};

			auth.disable_login_form = true;
			users.allow_sign_up = false;
		};

		provision = {
			datasources.settings = {
				apiVersion = 1;

				datasources = [{
					name = "Prometheus";
					uid = "prometheus";
					type = "prometheus";
					access = "proxy";
					url = "http://127.0.0.1:9090";
					isDefault = true;
				}];
			};

			dashboards.settings = {
				apiVersion = 1;

				providers = [{
					name = "wuvt";
					options.path = ./dashboards;
				}];
			};
		};
	};

	systemd.services.grafana.preStart = ''
		if [ ! -s ${config.services.grafana.dataDir}/secret_key ]; then
			(umask 077 && head -c 32 /dev/urandom | base64 -w0 > ${config.services.grafana.dataDir}/secret_key)
		fi
	'';

	networking.firewall.interfaces.${lanInterface}.allowedTCPPorts = [ 3000 ];
}
