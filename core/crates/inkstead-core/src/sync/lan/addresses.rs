// SPDX-License-Identifier: GPL-3.0-or-later

//! Addresses for pairing QR codes and invites. A VPN or cellular connection
//! can own the default route while Wi-Fi still reaches the other device.

use std::net::{IpAddr, Ipv4Addr, SocketAddr, UdpSocket};

pub(crate) fn local_addresses(port: u16) -> Vec<String> {
    addresses_for(port, interface_addresses())
}

fn addresses_for(port: u16, mut ips: Vec<IpAddr>) -> Vec<String> {
    ips.retain(usable);
    if ips.is_empty() {
        // Some platforms restrict interface enumeration. Connecting a UDP
        // socket picks a route without sending any data.
        for (bind, target) in [("0.0.0.0", "192.0.2.1"), ("::", "2001:db8::1")] {
            if let Ok(socket) = UdpSocket::bind((bind, 0))
                && socket.connect((target, 9)).is_ok()
                && let Ok(addr) = socket.local_addr()
                && usable(&addr.ip())
            {
                ips.push(addr.ip());
            }
        }
    }
    if ips.is_empty() {
        ips.push(Ipv4Addr::LOCALHOST.into());
    }
    // Try private IPv4 addresses first, preserving interface order within each group.
    ips.sort_by_key(|ip| !matches!(ip, IpAddr::V4(v4) if v4.is_private()));
    let mut out = Vec::new();
    for ip in ips {
        let address = SocketAddr::new(ip, port).to_string();
        if !out.contains(&address) {
            out.push(address);
        }
    }
    out
}

fn usable(ip: &IpAddr) -> bool {
    let ip = ip.to_canonical();
    !ip.is_loopback()
        && !ip.is_unspecified()
        && !ip.is_multicast()
        && match ip {
            IpAddr::V4(v4) => !v4.is_broadcast(),
            // The interface index needed to dial one is local to the joiner.
            IpAddr::V6(v6) => !v6.is_unicast_link_local(),
        }
}

#[cfg(unix)]
fn interface_addresses() -> Vec<IpAddr> {
    let mut ips = Vec::new();
    let mut head = std::ptr::null_mut();
    // SAFETY: getifaddrs owns the list until freeifaddrs. Check each
    // address's family before reading its concrete type and copy only IPs.
    unsafe {
        if libc::getifaddrs(&mut head) != 0 {
            return ips;
        }
        let mut next = head;
        while let Some(entry) = next.as_ref() {
            next = entry.ifa_next;
            let flags = entry.ifa_flags as libc::c_int;
            if flags & libc::IFF_UP == 0
                || flags & (libc::IFF_LOOPBACK | libc::IFF_POINTOPOINT) != 0
                || entry.ifa_addr.is_null()
            {
                continue;
            }
            let addr = entry.ifa_addr;
            match (*addr).sa_family as libc::c_int {
                libc::AF_INET => {
                    let v4 = (*addr.cast::<libc::sockaddr_in>()).sin_addr;
                    ips.push(IpAddr::from(v4.s_addr.to_ne_bytes()));
                }
                libc::AF_INET6 => {
                    let v6 = (*addr.cast::<libc::sockaddr_in6>()).sin6_addr;
                    ips.push(IpAddr::from(v6.s6_addr));
                }
                _ => {}
            }
        }
        libc::freeifaddrs(head);
    }
    ips
}

#[cfg(windows)]
fn interface_addresses() -> Vec<IpAddr> {
    use windows_sys::Win32::NetworkManagement::IpHelper::{
        FreeMibTable, GetUnicastIpAddressTable, MIB_UNICASTIPADDRESS_ROW,
    };
    use windows_sys::Win32::Networking::WinSock::{
        AF_INET, AF_INET6, AF_UNSPEC, IpDadStatePreferred,
    };

    let mut ips = Vec::new();
    let mut table = std::ptr::null_mut();
    // SAFETY: on success the table holds NumEntries rows until FreeMibTable.
    // The address family selects the active member of the socket union.
    unsafe {
        if GetUnicastIpAddressTable(AF_UNSPEC, &mut table) != 0 {
            return ips;
        }
        let rows = (&raw const (*table).Table).cast::<MIB_UNICASTIPADDRESS_ROW>();
        for row in std::slice::from_raw_parts(rows, (*table).NumEntries as usize) {
            if row.DadState != IpDadStatePreferred || row.SkipAsSource {
                continue;
            }
            match row.Address.si_family {
                AF_INET => ips.push(IpAddr::from(
                    row.Address.Ipv4.sin_addr.S_un.S_addr.to_ne_bytes(),
                )),
                AF_INET6 => ips.push(IpAddr::from(row.Address.Ipv6.sin6_addr.u.Byte)),
                _ => {}
            }
        }
        FreeMibTable(table.cast());
    }
    ips
}

#[cfg(not(any(unix, windows)))]
fn interface_addresses() -> Vec<IpAddr> {
    Vec::new()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lan_offers_include_wifi_even_when_another_interface_comes_first() {
        let ips = [
            "100.64.0.2",
            "127.0.0.1",
            "::1",
            "fe80::1",
            "0.0.0.0",
            "::",
            "192.168.1.4",
            "fd00::4",
            "192.168.1.4",
        ];
        assert_eq!(
            addresses_for(5000, ips.iter().map(|s| s.parse().unwrap()).collect()),
            ["192.168.1.4:5000", "100.64.0.2:5000", "[fd00::4]:5000"]
        );
    }
}
