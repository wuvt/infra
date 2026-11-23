{ alsaOutput, basePath, trackmanUrl, environmentFile ? null }:
{ config, lib, pkgs, inputs, ... }:
let
	python = pkgs.python3.withPackages (ps: [ ps.requests ]);

	johnny-six = pkgs.stdenvNoCC.mkDerivation {
		pname = "johnny-six";
		version = inputs.johnny-six.shortRev;

		src = inputs.johnny-six;

		dontBuild = true;

		installPhase = ''
			install -d $out
			install -m 0444 radio.liq wuvt.liq $out/
			install -m 0444 config_env.liq $out/config.liq
			install -m 0555 get_track.py check_auth.py $out/
		'';
	};

	secret = lib.removeSuffix ".age" (builtins.baseNameOf environmentFile);
in
{
	imports = [ inputs.agenix.nixosModules.default ];

	age.secrets = lib.optionalAttrs (environmentFile != null) {
		${secret}.file = environmentFile;
	};

	services.liquidsoap.streams.johnny-six = "${johnny-six}/wuvt.liq";

	systemd.services.johnny-six = {
		wants = [ "network-online.target" ];
		path = [ python pkgs.curl ];

		environment = {
			SCRIPT_PATH = "${johnny-six}";
			ALSA_OUTPUT = alsaOutput;
			BASE_PATH = basePath;
			TRACKMAN_URL = trackmanUrl;
		};

		serviceConfig = lib.optionalAttrs (environmentFile != null) {
			EnvironmentFile = config.age.secrets.${secret}.path;
		};
	};
}
