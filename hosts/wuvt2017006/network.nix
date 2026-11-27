{
	networking = {
		hostName = "wuvt2017006";
		useDHCP = false;
		interfaces.enp2s0f1.ipv4.addresses = [{
			address = "192.168.0.67";
			prefixLength = 24;
		}];
		defaultGateway = "192.168.0.1";
		nameservers = [ "192.168.0.1" ];

		firewall.enable = true;
	};
}
