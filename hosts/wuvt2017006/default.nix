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
			alsaInput = "plughw:CARD=USB,DEV=0";
			streamHost = "localhost";
			streamPort = 8000;
			metaName = "WUVT-FM 90.7 Blacksburg, VA";
			metaDescription = "The greatest radio station in the world";
			metaGenre = "College radio";
			metaUrl = "https://www.wuvt.vt.edu";
			mountPrefix = "wuvt";
			passwordFile = ../../secrets/fm-stream-password.age;
		})

		./network.nix
	];
}
