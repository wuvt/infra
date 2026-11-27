{
	hardware.enableAllHardware = true;

	fileSystems."/" = {
		device = "/dev/disk/by-label/nixos";
		fsType = "ext4";
	};

	swapDevices = [{
		device = "/var/lib/swapfile";
		size = 8 * 1024; #MiB
	}];
}
