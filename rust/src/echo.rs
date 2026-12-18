use std::net::Ipv4Addr;
use std::time::{Duration, Instant};

const TIMEOUT: Duration = Duration::from_millis(450);

#[cfg(windows)]
pub(crate) fn probe(ip: Ipv4Addr, sequence: u16) -> Option<Duration> {
    use windows_sys::Win32::Foundation::INVALID_HANDLE_VALUE;
    use windows_sys::Win32::NetworkManagement::IpHelper::{
        IcmpCloseHandle, IcmpCreateFile, IcmpSendEcho, ICMP_ECHO_REPLY,
    };
    let address = u32::from_ne_bytes(ip.octets());
    let data = sequence.to_be_bytes();
    let mut storage = [0_u64; 16];
    unsafe {
        let handle = IcmpCreateFile();
        if handle == INVALID_HANDLE_VALUE || handle.is_null() {
            return None;
        }
        let start = Instant::now();
        let replies = IcmpSendEcho(
            handle,
            address,
            data.as_ptr().cast(),
            data.len() as u16,
            std::ptr::null(),
            storage.as_mut_ptr().cast(),
            std::mem::size_of_val(&storage) as u32,
            TIMEOUT.as_millis() as u32,
        );
        let elapsed = start.elapsed();
        IcmpCloseHandle(handle);
        if replies == 0 {
            return None;
        }
        let reply = &*storage.as_ptr().cast::<ICMP_ECHO_REPLY>();
        if reply.Status != 0 || reply.Address != address || reply.DataSize as usize != data.len() {
            return None;
        }
        // IP Helper places the echoed payload inside the caller's response buffer.
        let offset = (reply.Data as usize).checked_sub(storage.as_ptr() as usize)?;
        let bytes = std::slice::from_raw_parts(
            storage.as_ptr().cast::<u8>(),
            std::mem::size_of_val(&storage),
        );
        (bytes.get(offset..)?.get(..data.len())? == data).then_some(elapsed)
    }
}

#[cfg(unix)]
pub(crate) fn probe(ip: Ipv4Addr, sequence: u16) -> Option<Duration> {
    use std::net::{SocketAddrV4, UdpSocket};
    use std::os::fd::FromRawFd;
    let socket = unsafe {
        let fd = libc::socket(libc::AF_INET, libc::SOCK_DGRAM, libc::IPPROTO_ICMP);
        if fd < 0 {
            return None;
        }
        UdpSocket::from_raw_fd(fd)
    };
    socket.set_write_timeout(Some(TIMEOUT)).ok()?;
    let mut packet = *b"\x08\0\0\0\0\0\0\0ktixecho";
    packet[6..8].copy_from_slice(&sequence.to_be_bytes());
    let sum = packet
        .chunks_exact(2)
        .map(|c| u16::from_be_bytes([c[0], c[1]]) as u32)
        .sum::<u32>();
    let folded = (sum & 0xffff) + (sum >> 16);
    let checksum = !((folded + (folded >> 16)) as u16);
    packet[2..4].copy_from_slice(&checksum.to_be_bytes());
    let start = Instant::now();
    socket.send_to(&packet, SocketAddrV4::new(ip, 0)).ok()?;
    let mut buffer = [0u8; 128];
    while let Some(remaining) = TIMEOUT.checked_sub(start.elapsed()) {
        socket.set_read_timeout(Some(remaining)).ok()?;
        let (n, source) = socket.recv_from(&mut buffer).ok()?;
        if source.ip() == ip && matches_echo(&buffer[..n], &packet) {
            return Some(start.elapsed());
        }
    }
    None
}

#[cfg(any(unix, test))]
fn matches_echo(bytes: &[u8], sent: &[u8]) -> bool {
    // Darwin includes the IPv4 header. Linux datagram ping sockets omit it.
    let offset = match bytes.first() {
        Some(&v) if v >> 4 == 4 && v & 15 >= 5 => usize::from(v & 15) * 4,
        _ => 0,
    };
    let Some(reply) = bytes.get(offset..) else {
        return false;
    };
    reply.len() == sent.len() && reply.len() >= 8 && reply[..2] == [0, 0] && reply[6..] == sent[6..]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_only_replies_for_this_request() {
        let sent = *b"\x08\0\0\0\0\0\0\x03ktixecho";
        let mut reply = sent;
        reply[0] = 0;
        assert!(matches_echo(&reply, &sent));
        let mut with_header = vec![0; 20];
        with_header[0] = 0x45;
        with_header.extend_from_slice(&reply);
        assert!(matches_echo(&with_header, &sent));
        assert!(!matches_echo(&with_header[..15], &sent));
        reply[7] += 1;
        assert!(!matches_echo(&reply, &sent));
        assert!(!matches_echo(&sent, &sent));
    }

    #[test]
    #[ignore = "requires OS support for unprivileged ICMP"]
    fn measures_local_echo() {
        assert!(probe(Ipv4Addr::LOCALHOST, 0).is_some());
    }
}
