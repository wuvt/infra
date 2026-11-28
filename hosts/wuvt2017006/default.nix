{ ... }:
{
	imports = [
		../../modules/base.nix
		../../modules/disks.nix
		../../modules/comin.nix
		../../modules/openssh.nix
		../../users/ladmin.nix
		../../modules/hostkey.nix
		(import ../../modules/icecast.nix {
			hostname = "stream.wuvt.vt.edu";
			mountPrefix = "wuvt";
			sourcePasswordFile = ../../secrets/fm-stream-password.age;
			adminPasswordFile = ../../secrets/ladmin-password.age;
		})
		(import ../../modules/stream-generator.nix {
			sdpFile = ./optimod8700.sdp;
			aoipInterface = "enp2s0f0";
			streamHost = "localhost";
			streamPort = 8000;
			metaName = "WUVT-FM 90.7 Blacksburg, VA";
			metaDescription = "The greatest radio station in the world";
			metaGenre = "College radio";
			metaUrl = "https://www.wuvt.vt.edu";
			mountPrefix = "wuvt";
			trackmanUrl = "https://trackman-fm.apps.wuvt.vt.edu/api/playlists/latest_track";
			metricsPort = 9101;
			passwordFile = ../../secrets/fm-stream-password.age;
		})

		(import ../../modules/ptp.nix {
			interface = "enp2s0f0";
		})

		(import ../../modules/metrics.nix {
			listenAddress = "192.168.0.67";
			lanInterface = "enp2s0f1";
			metricsPort = 9101;
		})

		./network.nix
	];
}
