{ basePath, trackmanUrl, sink, outputGain ? -12, environmentFile ? null }:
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
			install -m 0444 radio.liq $out/
			install -m 0444 config_env.liq $out/config.liq
			install -m 0444 ${./automation.liq} $out/wuvt.liq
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
		after = [ "network-online.target" "pipewire.service" ];

		# The output lives in pipewire, so this goes down and comes back up
		# with it rather than being left holding a dead device.
		partOf = [ "pipewire.service" ];
		path = [ python pkgs.curl ];

		environment = {
			SCRIPT_PATH = "${johnny-six}";
			BASE_PATH = basePath;
			TRACKMAN_URL = trackmanUrl;
			AES67_SINK = sink;
			OUTPUT_GAIN = "${toString outputGain}.";

			# The system wide instance, since this runs as a service rather
			# than in a session.
			PULSE_SERVER = "unix:/run/pulse/native";
		};

		serviceConfig = {
			SupplementaryGroups = [ "pipewire" ];
		} // lib.optionalAttrs (environmentFile != null) {
			EnvironmentFile = config.age.secrets.${secret}.path;
		};
	};
}
