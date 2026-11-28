{ interface, domain ? 0, priority1 ? 127 }:
{ pkgs, ... }:
let
	# The aes67 media profile: ptp over udp/ipv4, end to end delay, domain 0,
	# and rates inside the ranges the profile allows (sync -4..1, announce 0..4,
	# announce timeout 2..10, delay request -4..5). 8 sync/s is what the aoip
	# devices expect and what wheatnet's clock master blade locks to.
	config = pkgs.writeText "ptp4l.conf" ''
		[global]
		domainNumber		${toString domain}
		priority1		${toString priority1}
		priority2		128
		logSyncInterval		-3
		logAnnounceInterval	0
		announceReceiptTimeout	3
		logMinDelayReqInterval	0
		delay_mechanism		E2E
		network_transport	UDPv4

		# Aes67 is written against ieee 1588-2008, so the messages say 2.0
		# rather than the 2.1 of 1588-2019 that linuxptp sends by default.
		ptp_minor_version	0

		# No nic on this box timestamps in hardware, so the kernel timestamps
		# and the system clock is the time source. The polling timeout has to be
		# generous for software timestamps or transmits are logged as lost.
		time_stamping		software
		tx_timestamp_timeout	50

		# Tai minus utc, unchanged since 2017.
		utc_offset		37

		summary_interval	6
	'';
in
{
	systemd.services.ptp4l = {
		description = "PTP grandmaster for the aoip network";

		wantedBy = [ "multi-user.target" ];
		wants = [ "network-online.target" ];
		after = [ "network-online.target" ];

		serviceConfig = {
			ExecStart = "${pkgs.linuxptp}/bin/ptp4l -f ${config} -i ${interface}";
			Restart = "always";
			RestartSec = 5;
			ProtectHome = true;
			PrivateTmp = true;
		};
	};

	environment.systemPackages = [ pkgs.linuxptp ];

	# Event and general messages. The group is the only multicast address the
	# end to end delay mechanism uses.
	networking = {
		firewall.interfaces.${interface}.allowedUDPPorts = [ 319 320 ];

		interfaces.${interface}.ipv4.routes = [{
			address = "224.0.1.129";
			prefixLength = 32;
		}];
	};
}
