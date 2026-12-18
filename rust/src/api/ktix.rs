use std::net::Ipv4Addr;

/// One bounded IPv4 echo. The caller runs this on the measurement isolate.
#[flutter_rust_bridge::frb(sync)]
pub fn router_echo(address: String, sequence: u16) -> Option<f64> {
    let ip: Ipv4Addr = address.parse().ok()?;
    if !ip.is_private() || sequence >= 5 {
        return None;
    }
    crate::echo::probe(ip, sequence).map(|rtt| rtt.as_secs_f64() * 1000.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_untrusted_targets_before_opening_a_socket() {
        for target in [
            "1.1.1.1",
            "127.0.0.1",
            "0.0.0.0",
            "10.0.1",
            "localhost",
            "::1",
            "224.0.0.1",
        ] {
            assert_eq!(router_echo(target.into(), 0), None);
        }
        assert_eq!(router_echo("192.168.1.1".into(), 5), None);
    }
}
