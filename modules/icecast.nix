{ hostname, mountPrefix, sourcePasswordFile, adminPasswordFile, metadataPasswordFile }:
{ config, lib, pkgs, inputs, ... }:
let
	webroot = "/var/lib/icecast/web";

	installWebroot = pkgs.writeShellScript "icecast-webroot" ''
		install -d -m 0755 ${webroot}
		cp -rT --no-preserve=mode,ownership ${pkgs.icecast}/share/icecast/web ${webroot}
		chmod -R u+rwX ${webroot}
	'';

	sourceSecret = lib.removeSuffix ".age" (builtins.baseNameOf sourcePasswordFile);
	adminSecret = lib.removeSuffix ".age" (builtins.baseNameOf adminPasswordFile);
	metadataSecret = lib.removeSuffix ".age" (builtins.baseNameOf metadataPasswordFile);
in
{
	imports = [
		./services/icecast.nix
		inputs.agenix.nixosModules.default
	];

	age.secrets = {
		${sourceSecret}.file = sourcePasswordFile;
		${adminSecret}.file = adminPasswordFile;
		${metadataSecret}.file = metadataPasswordFile;
	};

	services.icecast = {
		enable = true;

		inherit hostname;

		paths = {
			inherit webroot;
			tls-certificate = "${config.security.acme.certs.${hostname}.directory}/full.pem";
		};

		listen-socket = [
			{ port = 80; }
			{
				port = 443;
				tls = true;
			}
			{ port = 8000; }
			{
				port = 8443;
				tls = true;
			}
		];

		authentication = {
			source.passwordFile = config.age.secrets.${sourceSecret}.path;

			admin = {
				user = "ladmin";
				passwordFile = config.age.secrets.${adminSecret}.path;
			};

			# metadater runs off this box and only needs to set titles, so it gets
			# a credential that can do nothing else.
			roles = [{
				name = "metadata";
				user = "metadater";
				passwordFile = config.age.secrets.${metadataSecret}.path;

				acl = {
					allow-method = "get";
					allow-admin = "metadata";
					deny-web = "*";
				};
			}];
		};

		extraConfig = ''
			<limits>
				<clients>800</clients>
				<sources>16</sources>
				<queue-size>524288</queue-size>
				<client-timeout>30</client-timeout>
				<header-timeout>15</header-timeout>
				<source-timeout>10</source-timeout>
				<burst-size>65535</burst-size>
			</limits>

			<fileserve>1</fileserve>

			<paths>
				<alias source="/${mountPrefix}" dest="/${mountPrefix}.ogg"/>
				<alias source="/${mountPrefix}-hq" dest="/${mountPrefix}-hq.ogg"/>
				<alias source="/${mountPrefix}-lb" dest="/${mountPrefix}-lb.ogg"/>
			</paths>

			<logging>
				<accesslog>access.log</accesslog>
				<errorlog>-</errorlog>
				<loglevel>3</loglevel>
				<logsize>10000</logsize>
			</logging>
		'';
	};

	security.acme = {
		acceptTerms = true;
		defaults.email = "it@wuvt.vt.edu";

		certs.${hostname} = {
			inherit webroot;
			reloadServices = [ "icecast.service" ];
		};
	};

	networking.firewall.allowedTCPPorts = [ 80 443 8000 8443 ];

	systemd.services.icecast.serviceConfig = {
		SupplementaryGroups = [ "acme" ];
		ExecStartPre = [ "+${installWebroot}" ];
		AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
		Restart = "always";
	};
}
