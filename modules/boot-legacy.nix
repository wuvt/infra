{ config, ... }:
{
	boot.loader.grub = {
		enable = true;
		device = "/dev/sda";
	};

	services.comin.hostname = "${config.networking.hostName}-legacy";
}
