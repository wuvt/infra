{
	config,
	lib,
	options,
	pkgs,
	...
}:
let
	cfg = config.services.icecast;

	# An option's default is injected as a definition, so isDefined is always
	# true. Only the priority tells a definition from a default apart.
	isSet = option: option.highestPrio < (lib.mkOptionDefault null).priority;

	legacyListen = isSet options.services.icecast.listen.port || isSet options.services.icecast.listen.address;

	sockets =
		if legacyListen then
			[
				{
					port = cfg.listen.port;
					bind-address = cfg.listen.address;
					tls = false;
					shoutcast-mount = null;
				}
			]
		else
			cfg.listen-socket;

	listenSockets = lib.concatMapStrings (socket: ''
		<listen-socket>
			<port>${toString socket.port}</port>${lib.optionalString (socket.bind-address != null) "
			<bind-address>${socket.bind-address}</bind-address>"}${lib.optionalString socket.tls "
			<tls>1</tls>"}${lib.optionalString (socket.shoutcast-mount != null) "
			<shoutcast-mount>${socket.shoutcast-mount}</shoutcast-mount>"}
		</listen-socket>
	'') sockets;

	passwordFile =
		name: opts:
		if opts.passwordFile != null then
			opts.passwordFile
		else if opts.password != null then
			pkgs.writeText "icecast-${name}" opts.password
		else
			null;

	credentials = lib.filterAttrs (_: file: file != null) ({
		source-password = passwordFile "source-password" cfg.authentication.source;
		relay-password = passwordFile "relay-password" cfg.authentication.relay;
		admin-password = passwordFile "admin-password" cfg.authentication.admin;
	} // lib.listToAttrs (map (role: {
		name = "role-${role.name}";
		value = role.passwordFile;
	}) cfg.authentication.roles));

	roleAttributes =
		role:
		lib.concatStrings (
			lib.mapAttrsToList (name: value: " ${name}=\"${lib.escapeXML value}\"") role.acl
		);

	configBody = pkgs.writeText "icecast-body.xml" ''
		<hostname>${cfg.hostname}</hostname>

		<paths>
			<logdir>/var/log/icecast</logdir>
			<adminroot>${pkgs.icecast}/share/icecast/admin</adminroot>
			<webroot>${cfg.paths.webroot}</webroot>
			${lib.optionalString (cfg.paths.tls-certificate != null) "<tls-certificate>${cfg.paths.tls-certificate}</tls-certificate>"}
			${lib.optionalString (cfg.paths.mime-types != null) "<mime-types>${cfg.paths.mime-types}</mime-types>"}
			<alias source="/" dest="/status.xsl"/>
		</paths>

		${listenSockets}

		<security>
			<chroot>0</chroot>
		</security>

		${cfg.extraConfig}
	'';

	generateConfig = pkgs.writeShellScript "icecast-generate-config" ''
		set -euo pipefail
		umask 077

		# secret() runs in a subshell, where neither set -u nor a failed read can
		# abort the render, so the credentials are checked up front. systemd only
		# provides them to the commands that start the service.
		: "''${CREDENTIALS_DIRECTORY:?}"
		${lib.concatMapStrings (name: ''
			test -s "$CREDENTIALS_DIRECTORY/${name}"
		'') (lib.attrNames credentials)}
		# Also quotes, since a role's password is written as an xml attribute.
		xml_escape() {
		  local s=$1
		  s=''${s//'&'/'&amp;'}
		  s=''${s//'<'/'&lt;'}
		  s=''${s//'>'/'&gt;'}
		  s=''${s//'"'/'&quot;'}
		  printf '%s' "$s"
		}

		secret() {
		  xml_escape "$(<"$CREDENTIALS_DIRECTORY/$1")"
		}

		{
		  printf '<?xml version="1.0"?>\n'
		  printf '<icecast>\n'
		  printf '  <authentication>\n'
		  ${lib.optionalString (credentials ? source-password) ''
		    printf '    <source-password>%s</source-password>\n' "$(secret source-password)"
		  ''}
		  ${lib.optionalString (credentials ? relay-password) ''
		    printf '    <relay-user>%s</relay-user>\n' ${lib.escapeShellArg (lib.escapeXML cfg.authentication.relay.user)}
		    printf '    <relay-password>%s</relay-password>\n' "$(secret relay-password)"
		  ''}
		  printf '    <admin-user>%s</admin-user>\n' ${lib.escapeShellArg (lib.escapeXML cfg.authentication.admin.user)}
		  printf '    <admin-password>%s</admin-password>\n' "$(secret admin-password)"
		  ${lib.concatMapStrings (role: ''
		    printf '    <role type="static"${roleAttributes role}>\n'
		    printf '      <option name="username" value="%s"/>\n' ${lib.escapeShellArg (lib.escapeXML role.user)}
		    printf '      <option name="password" value="%s"/>\n' "$(secret role-${role.name})"
		    printf '    </role>\n'
		  '') cfg.authentication.roles}
		  printf '  </authentication>\n'
		  cat ${configBody}
		  printf '</icecast>\n'
		} > /run/icecast/icecast.xml
	'';

in
{
	disabledModules = [ "services/audio/icecast.nix" ];

	###### interface

	options = {

		services.icecast = {

			enable = lib.mkEnableOption "Icecast server";

			hostname = lib.mkOption {
				type = lib.types.nullOr lib.types.str;
				description = "DNS name or IP address that will be used for the stream directory lookups or possibly the playlist generation if a Host header is not provided.";
				default = config.networking.domain;
				defaultText = lib.literalExpression "config.networking.domain";
			};

			authentication = {
				source = {
					password = lib.mkOption {
						type = lib.types.nullOr lib.types.str;
						default = null;
						description = ''
							`<source-password>`: password sources use to connect, as user `source`.
							It can be changed per mount point. If unset, it is not written.

							::: {.warning}
							The password is written to the Nix store, which is world-readable.
							Use [](#opt-services.icecast.authentication.source.passwordFile) instead.
							:::
						'';
					};

					passwordFile = lib.mkOption {
						type = lib.types.nullOr lib.types.path;
						default = null;
						example = "/run/secrets/icecast-source-password";
						description = ''
							File containing the `<source-password>`.

							It is read with systemd's `LoadCredential=`, so the file can be owned by
							root and is never copied into the Nix store.
						'';
					};
				};

				relay = {
					user = lib.mkOption {
						type = lib.types.str;
						default = "relay";
						description = ''
							`<relay-user>`: user name a slave server presents to request the list
							of streams to relay. Only written if a relay password is set.
						'';
					};

					password = lib.mkOption {
						type = lib.types.nullOr lib.types.str;
						default = null;
						description = ''
							`<relay-password>`: password a slave server presents to request the
							list of streams to relay. If unset, no relay credentials are written.

							::: {.warning}
							The password is written to the Nix store, which is world-readable.
							Use [](#opt-services.icecast.authentication.relay.passwordFile) instead.
							:::
						'';
					};

					passwordFile = lib.mkOption {
						type = lib.types.nullOr lib.types.path;
						default = null;
						example = "/run/secrets/icecast-relay-password";
						description = ''
							File containing the `<relay-password>`.

							It is read with systemd's `LoadCredential=`, so the file can be owned by
							root and is never copied into the Nix store.
						'';
					};
				};

				admin = {
					user = lib.mkOption {
						type = lib.types.str;
						default = "admin";
						description = "`<admin-user>`: user name used for all administration functions.";
					};

					password = lib.mkOption {
						type = lib.types.nullOr lib.types.str;
						default = null;
						description = ''
							`<admin-password>`: password used for all administration functions,
							such as retrieving statistics and accessing the web admin screens.
							Exactly one of this or [](#opt-services.icecast.authentication.admin.passwordFile)
							must be set.

							::: {.warning}
							The password is written to the Nix store, which is world-readable.
							Use [](#opt-services.icecast.authentication.admin.passwordFile) instead.
							:::
						'';
					};

					passwordFile = lib.mkOption {
						type = lib.types.nullOr lib.types.path;
						default = null;
						example = "/run/secrets/icecast-admin-password";
						description = ''
							File containing the `<admin-password>`.

							It is read with systemd's `LoadCredential=`, so the file can be owned by
							root and is never copied into the Nix store.
						'';
					};
				};

				roles = lib.mkOption {
					default = [ ];
					example = lib.literalExpression ''
						[{
							name = "metadata";
							user = "metadater";
							passwordFile = "/run/secrets/icecast-metadata-password";
							acl = {
								allow-method = "get";
								allow-admin = "metadata";
								deny-web = "*";
							};
						}]
					'';
					description = ''
						`<role type="static">`: users that exist alongside the source and admin
						passwords, each limited to what its `acl` allows. Use these to hand out a
						credential for one job, such as updating metadata, instead of sharing the
						source or admin password.
					'';
					type = lib.types.listOf (lib.types.submodule {
						options = {
							name = lib.mkOption {
								type = lib.types.str;
								description = "Name of the role, used to label its credential.";
							};

							user = lib.mkOption {
								type = lib.types.str;
								description = "Username the client authenticates with.";
							};

							passwordFile = lib.mkOption {
								type = lib.types.path;
								description = ''
									File containing the role's password.

									It is read with systemd's `LoadCredential=`, so the file can be
									owned by root and is never copied into the Nix store.
								'';
							};

							acl = lib.mkOption {
								type = lib.types.attrsOf lib.types.str;
								default = { };
								description = ''
									Attributes set on the `<role>`, such as `allow-admin`,
									`deny-web`, `allow-method` or `deny-all`. Anything not allowed
									is denied.
								'';
							};
						};
					});
				};
			};

			paths = {
				webroot = lib.mkOption {
					type = lib.types.path;
					default = "${pkgs.icecast}/share/icecast/web";
					defaultText = lib.literalExpression ''"''${pkgs.icecast}/share/icecast/web"'';
					example = "/var/lib/icecast/web";
					description = ''
						`<webroot>`: directory static file requests are served from.

						The default is read-only. Point this at a writable directory to
						serve files Icecast does not ship itself.
					'';
				};

				tls-certificate = lib.mkOption {
					type = lib.types.nullOr lib.types.path;
					default = null;
					example = "/var/lib/acme/stream.example.org/full.pem";
					description = ''
						`<tls-certificate>`: if specified, this points to the location of a
						file that contains both the X.509 private and public key. This is
						required for HTTPS support to be enabled. Please note that the user
						Icecast is running as must be able to read the file. Failing to
						ensure this will cause a "Invalid cert file" WARN message, just as if
						the file wasn't there.
					'';
				};

				mime-types = lib.mkOption {
					type = lib.types.nullOr lib.types.path;
					default = "${pkgs.mailcap}/etc/mime.types";
					defaultText = lib.literalExpression ''"''${pkgs.mailcap}/etc/mime.types"'';
					description = ''
						`<mime-types>`: this optional tag specified a path to a mimetypes file
						that Icecast will use to map file extensions to mime-types when
						serving files.

						Icecast is built with `/etc/mime.types` as its default, which NixOS
						does not create. Without this it warns on start and falls back to a
						handful of built-in types.
					'';
				};
			};

			listen-socket = lib.mkOption {
				type = lib.types.listOf (
					lib.types.submodule {
						options = {
							port = lib.mkOption {
								type = lib.types.port;
								description = "The TCP port that will be used to accept client connections.";
							};

							bind-address = lib.mkOption {
								type = lib.types.nullOr lib.types.str;
								default = null;
								example = "127.0.0.1";
								description = ''
									An optional IP address that can be used to bind to a specific
									network card. If not supplied, then it will bind to all
									interfaces.
								'';
							};

							tls = lib.mkOption {
								type = lib.types.bool;
								default = false;
								description = ''
									If set will enable HTTPS on this listen-socket. Icecast must have
									been compiled against OpenSSL to be able to do so.
								'';
							};

							shoutcast-mount = lib.mkOption {
								type = lib.types.nullOr lib.types.str;
								default = null;
								example = "/live.mp3";
								description = ''
									An optional mountpoint setting to be used when Shoutcast DSP
									compatible clients connect. Defining this within a listen-socket
									group tells Icecast that this port and the subsequent port are to
									be used for Shoutcast compatible source clients.
								'';
							};
						};
					}
				);
				default = [ { port = 8000; } ];
				example = [
					{ port = 8000; }
					{
						port = 8443;
						tls = true;
					}
				];
				description = ''
					`<listen-socket>`: the sockets Icecast accepts connections on.
				'';
			};

			listen = {
				port = lib.mkOption {
					type = lib.types.port;
					description = "Deprecated, use [](#opt-services.icecast.listen-socket) instead.";
					default = 8000;
				};

				address = lib.mkOption {
					type = lib.types.str;
					description = "Deprecated, use [](#opt-services.icecast.listen-socket) instead.";
					default = "::";
				};
			};

			extraConfig = lib.mkOption {
				type = lib.types.lines;
				default = "";
				description = ''
					Extra configuration added to {file}`icecast.xml` inside the `<icecast>` element.

					Configure the top-level `<authentication>` block with
					[](#opt-services.icecast.authentication) instead of adding it here.
					The contents of this option are written to the Nix store, which is
					world-readable.
				'';
			};

		};

	};

	###### implementation

	config = lib.mkIf cfg.enable {

		warnings = lib.optional legacyListen "services.icecast.listen is deprecated, use services.icecast.listen-socket instead.";

		assertions = [
			{
				assertion = !(legacyListen && isSet options.services.icecast.listen-socket);
				message = "services.icecast.listen is deprecated and cannot be combined with services.icecast.listen-socket.";
			}
			{
				assertion =
					(cfg.authentication.admin.password == null)
					!= (cfg.authentication.admin.passwordFile == null);
				message = "Exactly one of services.icecast.authentication.admin.password or services.icecast.authentication.admin.passwordFile must be set.";
			}
			{
				assertion =
					cfg.authentication.source.password == null
					|| cfg.authentication.source.passwordFile == null;
				message = "Only one of services.icecast.authentication.source.password or services.icecast.authentication.source.passwordFile may be set.";
			}
			{
				assertion =
					cfg.authentication.relay.password == null
					|| cfg.authentication.relay.passwordFile == null;
				message = "Only one of services.icecast.authentication.relay.password or services.icecast.authentication.relay.passwordFile may be set.";
			}
		];

		systemd.services.icecast = {
			after = [ "network.target" ];
			description = "Icecast Network Audio Streaming Server";
			wantedBy = [ "multi-user.target" ];

			serviceConfig = {
				Type = "simple";
				DynamicUser = true;
				LoadCredential = lib.mapAttrsToList (name: file: "${name}:${file}") credentials;
				ExecStartPre = [ generateConfig ];
				ExecStart = toString [
					(lib.getExe pkgs.icecast)
					"-c"
					"/run/icecast/icecast.xml"
				];
				ExecReload = toString [
					(lib.getExe' pkgs.coreutils "kill")
					"-HUP"
					"$MAINPID"
				];
				RuntimeDirectory = "icecast";
				RuntimeDirectoryMode = "0700";
				LogsDirectory = "icecast";
			};
		};

	};

}
