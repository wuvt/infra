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
			metadataPasswordFile = ../../secrets/metadater-password.age;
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
			metricsPort = 9101;
			passwordFile = ../../secrets/fm-stream-password.age;
		})

		(import ../../modules/aes67.nix {
			interface = "enp2s0f0";
			streamAddress = "239.192.32.101";
			sessionName = "WUVT AM Automation";
			sink = "am-auto";
		})

		(import ../../modules/automation.nix {
			basePath = "http://titanic.wuvt.vt.edu/automation";
			trackmanUrl = "https://trackman-am.apps.wuvt.vt.edu/api/automation/log";
			sink = "am-auto";
			environmentFile = ../../secrets/am-johnny-six.env.age;
		})

		(import ../../modules/ptp.nix {
			interface = "enp2s0f0";
		})

		(import ../../modules/pgmcheck.nix {
			sdpFile = ./am-pgm.sdp;
			aoipInterface = "enp2s0f0";
			remoteArchiveUrl = "titanic.wuvt.vt.edu";
			remoteArchivePath = "/fire/archive/pgmcheck/am";
			remoteArchiveUser = "johnny-six";
		})

		(import ../../modules/metrics.nix {
			listenAddress = "192.168.0.67";
			lanInterface = "enp2s0f1";
			metricsPort = 9101;
		})

		./network.nix
	];

	programs.ssh.knownHosts."titanic.wuvt.vt.edu".publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILFmwIKgUVEAgUEQ+C0NUaRH0coggYnEQSeJ/8ZNYuGl";
}
