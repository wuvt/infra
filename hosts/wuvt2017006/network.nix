{
	networking = {
		hostName = "wuvt2017006";
		useDHCP = false;
		interfaces = {
			enp2s0f1.ipv4.addresses = [{
				address = "192.168.0.67";
				prefixLength = 24;
			}];
			enp2s0f0 = {
				ipv4.addresses = [{
					address = "10.22.32.176";
					prefixLength = 24;
				}];
				ipv4.routes = [
					{
						address = "10.255.0.0";
						prefixLength = 24;
					}
					{
						address = "239.0.0.0";
						prefixLength = 8;
					}
				];
			};
		};
		defaultGateway = "192.168.0.1";
		nameservers = [ "192.168.0.1" ];

		firewall.enable = true;
	};
}
