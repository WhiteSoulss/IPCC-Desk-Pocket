//! Private bridge in the pinned idevice-ffi build. No address, file, arbitrary
//! profile or raw device response can be supplied by the UI.
use crate::{
    IdeviceHandle, core_device_proxy::AdapterHandle, rsd::RsdHandshakeHandle, run_sync_local,
};
use idevice::{Idevice, IdeviceError, RsdService};
use plist::{Dictionary as Dict, Value as V};
use std::{borrow::Cow, ffi::c_void, time::Duration};

const ID: &str = "net.ipccdesk.pocket.apn.cmhk";
const UUID: &str = "FEA5B1F4-D975-47FE-8F41-1358B6D890B6";
const NAME: &str = "IPCC Desk · CMHK (cmhk)";
const OLD: &str = "local.cmhk.roaming.apn";
const PROFILE: &[u8] = include_bytes!("CMHK.xml");
#[repr(i32)]
#[derive(Debug, PartialEq, Clone, Copy)]
enum State {
    Failed = 0,
    Absent = 1,
    Present = 2,
    Prompt = 3,
    Removed = 4,
    Conflict = 5,
    Other = 6,
    Unconfirmed = 7,
    Unowned = 8,
    Interrupted = 9,
    Waiting = 10,
}
struct Channel(Idevice);
impl RsdService for Channel {
    fn rsd_service_name() -> Cow<'static, str> {
        "com.apple.mobile.MCInstall.shim.remote".into()
    }
    async fn from_stream(stream: idevice::IdeviceSocket) -> Result<Self, IdeviceError> {
        let mut d = Idevice::new(stream, "IPCC Desk");
        d.rsd_checkin().await?;
        Ok(Self(d))
    }
}
fn request(kind: &str) -> Dict {
    let mut d = Dict::new();
    d.insert("RequestType".into(), kind.into());
    d
}
fn classify(d: &Dict) -> State {
    if d.get("Status").and_then(V::as_string) != Some("Acknowledged") {
        return State::Failed;
    }
    let Some(meta) = d.get("ProfileMetadata").and_then(V::as_dictionary) else {
        return if d
            .get("OrderedIdentifiers")
            .and_then(V::as_array)
            .is_some_and(|a| a.is_empty())
        {
            State::Absent
        } else {
            State::Failed
        };
    };
    let legacy = meta.contains_key(OLD);
    if let Some(order) = d.get("OrderedIdentifiers") {
        let Some(a) = order.as_array() else {
            return State::Failed;
        };
        // Do not infer "absent" from a partial or inconsistent list.
        let mut seen = std::collections::HashSet::new();
        for item in a {
            let Some(key) = item.as_string() else {
                return State::Failed;
            };
            if !seen.insert(key) || !meta.contains_key(key) {
                return State::Conflict;
            }
        }
        if seen.len() != meta.len() {
            return State::Conflict;
        }
    }
    if legacy {
        return if meta.contains_key(ID) {
            State::Conflict
        } else {
            State::Other
        };
    }
    // Some iOS versions expose only summary metadata, never assume that the
    // absence of a payload list means no other cellular settings are in use.
    for (key, value) in meta {
        let Some(row) = value.as_dictionary() else {
            return State::Conflict;
        };
        if key == ID {
            continue;
        }
        if let Some(items) = row.get("PayloadContent").and_then(V::as_array) {
            for item in items {
                let ty = item
                    .as_dictionary()
                    .and_then(|p| p.get("PayloadType"))
                    .and_then(V::as_string);
                if matches!(ty, Some("com.apple.cellular" | "com.apple.apn.managed")) {
                    return State::Conflict;
                }
            }
        }
    }
    let Some(entry) = meta.get(ID) else {
        return State::Absent;
    };
    let Some(m) = entry.as_dictionary() else {
        return State::Conflict;
    };
    if m.get("PayloadUUID").and_then(V::as_string) == Some(UUID)
        && m.get("PayloadVersion").and_then(V::as_unsigned_integer) == Some(1)
        && m.get("PayloadDisplayName").and_then(V::as_string) == Some(NAME)
        && m.get("PayloadRemovalDisallowed").and_then(V::as_boolean) == Some(false)
        && m.get("PayloadIdentifier")
            .is_none_or(|x| x.as_string() == Some(ID))
    {
        State::Present
    } else {
        State::Conflict
    }
}
// Only one operation can follow a fresh inventory. No arbitrary install or
// removal, no silent install, and no writes when checking status.
fn plan(target: i32, state: State, owned: bool, waiting: bool) -> Result<Dict, State> {
    match (target, state) {
        (2, State::Absent) if waiting => Err(State::Waiting),
        (2, State::Absent) => {
            let mut d = request("InstallProfile");
            d.insert("Payload".into(), V::Data(PROFILE.to_vec()));
            Ok(d)
        }
        (1, State::Present) if !owned => Err(State::Unowned),
        (1, State::Present) => {
            let mut id = Dict::new();
            id.insert("PayloadType".into(), "Configuration".into());
            id.insert("PayloadIdentifier".into(), ID.into());
            id.insert("PayloadUUID".into(), UUID.into());
            id.insert("PayloadVersion".into(), 1u64.into());
            let mut b = Vec::new();
            V::Dictionary(id)
                .to_writer_xml(&mut b)
                .map_err(|_| State::Failed)?;
            let mut d = request("RemoveProfile");
            d.insert("ProfileIdentifier".into(), V::Data(b));
            Ok(d)
        }
        _ => Err(state),
    }
}
async fn exchange(dev: &mut Idevice, req: Dict) -> Option<Dict> {
    let mut bytes = vec![0u8; 4];
    V::Dictionary(req).to_writer_xml(&mut bytes).ok()?;
    let len = (bytes.len() - 4) as u32;
    bytes[..4].copy_from_slice(&len.to_be_bytes());
    dev.send_raw(&bytes).await.ok()?;
    let size = u32::from_be_bytes(dev.read_raw(4).await.ok()?.try_into().ok()?) as usize;
    if !(1..=4 * 1024 * 1024).contains(&size) {
        return None;
    }
    let body = dev.read_raw(size).await.ok()?;
    let reply = V::from_reader(std::io::Cursor::new(body))
        .ok()?
        .into_dictionary()?;
    if reply.get("Status")?.as_string()? != "Acknowledged" {
        return None;
    }
    Some(reply)
}
async fn inspect(dev: &mut Idevice) -> State {
    exchange(dev, request("GetProfileList"))
        .await
        .as_ref()
        .map_or(State::Failed, classify)
}
async fn transact(
    dev: &mut Idevice,
    target: i32,
    owned: bool,
    waiting: bool,
    mut guard: impl FnMut(i32) -> bool,
) -> State {
    if !guard(0) {
        return State::Interrupted;
    }
    let state = inspect(dev).await;
    let request = match plan(target, state, owned, waiting) {
        Ok(q) => q,
        Err(s) => return s,
    };
    // The caller rechecks foreground, network and its pending journal just
    // before the write. The guard never invokes a nested device runtime.
    if !guard(target) {
        return State::Interrupted;
    }
    if exchange(dev, request).await.is_none() {
        return State::Unconfirmed;
    }
    if target == 2 {
        return State::Prompt;
    }
    if guard(0) && inspect(dev).await == State::Absent {
        State::Removed
    } else {
        State::Unconfirmed
    }
}
/// Borrow either a connected classic client OR both RP handles for this
/// synchronous call. All handles are released by the existing caller.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn pocket_apn_run(
    classic: *mut IdeviceHandle,
    adapter: *mut AdapterHandle,
    handshake: *mut RsdHandshakeHandle,
    target: i32,
    owned: i32,
    waiting: i32,
    check: extern "C" fn(*mut c_void, i32) -> i32,
    ctx: *mut c_void,
) -> i32 {
    let valid = (classic.is_null() && !adapter.is_null() && !handshake.is_null())
        || (!classic.is_null() && adapter.is_null() && handshake.is_null());
    if !valid || !(0..=2).contains(&target) || ctx.is_null() {
        return 0;
    }
    let mut sent = false;
    run_sync_local(async {
        let guard = |action| {
            let ok = check(ctx, action) != 0;
            if action != 0 && ok {
                sent = true;
            }
            ok
        };
        let job = async move {
            let mut remote;
            let device = if !classic.is_null() {
                unsafe { &mut (*classic).0 }
            } else {
                let chan = Channel::connect_rsd(unsafe { &mut (*adapter).0 }, unsafe {
                    &mut (*handshake).0
                })
                .await;
                let Ok(ch) = chan else { return State::Failed };
                remote = ch;
                &mut remote.0
            };
            transact(device, target, owned != 0, waiting != 0, guard).await
        };
        match tokio::time::timeout(Duration::from_secs(16), job).await {
            Ok(result) => result,
            Err(_) if sent => State::Unconfirmed,
            Err(_) => State::Failed,
        }
    }) as i32
}
#[cfg(test)]
mod tests;
