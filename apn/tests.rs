use super::*;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
fn reply() -> Dict {
    let mut d = Dict::new();
    d.insert("Status".into(), "Acknowledged".into());
    d
}
fn metadata() -> Dict {
    V::from_reader(std::io::Cursor::new(PROFILE))
        .unwrap()
        .into_dictionary()
        .unwrap()
}
fn list(m: Option<Dict>) -> Dict {
    let mut profiles = Dict::new();
    profiles.insert("org.example.unrelated".into(), V::Dictionary(Dict::new()));
    if let Some(m) = m {
        profiles.insert(ID.into(), V::Dictionary(m));
    }
    let mut d = reply();
    d.insert("ProfileMetadata".into(), V::Dictionary(profiles));
    d
}
#[test]
fn metadata_must_match_exactly() {
    assert_eq!(classify(&list(None)), State::Absent);
    assert_eq!(classify(&list(Some(metadata()))), State::Present);
    assert_eq!(classify(&reply()), State::Failed);
    for key in [
        "PayloadUUID",
        "PayloadIdentifier",
        "PayloadVersion",
        "PayloadDisplayName",
        "PayloadRemovalDisallowed",
    ] {
        let mut m = metadata();
        m.insert(key.into(), "other".into());
        assert_eq!(classify(&list(Some(m))), State::Conflict);
    }
    let mut d = list(None);
    d.get_mut("ProfileMetadata")
        .unwrap()
        .as_dictionary_mut()
        .unwrap()
        .insert(OLD.into(), V::Dictionary(Dict::new()));
    assert_eq!(classify(&d), State::Other);
    let mut d = list(None);
    d.insert("OrderedIdentifiers".into(), V::Array(vec![ID.into()]));
    assert_eq!(classify(&d), State::Conflict);
}
#[test]
fn no_implicit_writes() {
    for s in [
        State::Absent,
        State::Present,
        State::Conflict,
        State::Failed,
        State::Other,
    ] {
        assert_eq!(plan(0, s, true, false), Err(s));
        assert_eq!(plan(9, s, true, false), Err(s));
        if s != State::Present {
            assert_eq!(plan(1, s, true, false), Err(s));
        }
        if s != State::Absent {
            assert_eq!(plan(2, s, false, false), Err(s));
        }
    }
    assert_eq!(plan(1, State::Present, false, false), Err(State::Unowned));
    assert_eq!(plan(2, State::Absent, false, true), Err(State::Waiting));
}
async fn simulate(target: i32, replies: Vec<Dict>, allowed: bool) -> (State, Vec<Dict>) {
    let (mut host, dev) = tokio::io::duplex(32768);
    let mut device = Idevice::new(Box::new(dev), "mock");
    let peer = tokio::spawn(async move {
        let mut reqs = vec![];
        for d in replies {
            let n = host.read_u32().await.unwrap() as usize;
            assert!(n < 10000);
            let mut b = vec![0; n];
            host.read_exact(&mut b).await.unwrap();
            reqs.push(
                V::from_reader(std::io::Cursor::new(b))
                    .unwrap()
                    .into_dictionary()
                    .unwrap(),
            );
            let mut b = vec![];
            V::Dictionary(d).to_writer_binary(&mut b).unwrap();
            host.write_u32(b.len() as u32).await.unwrap();
            host.write_all(&b).await.unwrap();
        }
        reqs
    });
    let state = transact(&mut device, target, true, false, |kind| {
        kind == 0 || allowed
    })
    .await;
    (state, peer.await.unwrap())
}
#[tokio::test]
async fn cn_only_requests_user_install() {
    let (s, v) = simulate(2, vec![list(None), reply()], true).await;
    assert_eq!(s, State::Prompt);
    assert_eq!(v[0], request("GetProfileList"));
    assert_eq!(v[1]["RequestType"].as_string(), Some("InstallProfile"));
    assert_eq!(v[1]["Payload"].as_data(), Some(PROFILE));
    assert_eq!(v[1].len(), 2);
    let (s, v) = simulate(2, vec![list(Some(metadata()))], true).await;
    assert_eq!(s, State::Present);
    assert_eq!(v.len(), 1);
}
#[tokio::test]
async fn hk_verify_removal_by_readback() {
    let (s, v) = simulate(1, vec![list(Some(metadata())), reply(), list(None)], true).await;
    assert_eq!(s, State::Removed);
    assert_eq!(v[1]["RequestType"].as_string(), Some("RemoveProfile"));
    let inner = V::from_reader(std::io::Cursor::new(
        v[1]["ProfileIdentifier"].as_data().unwrap(),
    ))
    .unwrap()
    .into_dictionary()
    .unwrap();
    assert_eq!(inner["PayloadIdentifier"].as_string(), Some(ID));
    assert_eq!(inner["PayloadUUID"].as_string(), Some(UUID));
    assert_eq!(v[2], request("GetProfileList"));
    assert_eq!(
        simulate(
            1,
            vec![list(Some(metadata())), reply(), list(Some(metadata()))],
            true
        )
        .await
        .0,
        State::Unconfirmed
    );
}
#[tokio::test]
async fn interruption_or_rejection_stops() {
    assert_eq!(
        simulate(2, vec![list(None)], false).await.0,
        State::Interrupted
    );
    assert_eq!(
        simulate(1, vec![list(Some(metadata()))], false).await.0,
        State::Interrupted
    );
    assert_eq!(
        simulate(2, vec![list(None), Dict::new()], true).await.0,
        State::Unconfirmed
    );
    assert_eq!(simulate(2, vec![Dict::new()], true).await.0, State::Failed);
}

#[tokio::test]
async fn status_only_never_mutates() {
    for m in [None, Some(metadata())] {
        let (state, v) = simulate(0, vec![list(m)], true).await;
        assert!(matches!(state, State::Present | State::Absent));
        assert_eq!(v, vec![request("GetProfileList")]);
    }
}
#[test]
fn other_cellular_profile_or_inconsistent_inventory_blocks_changes() {
    let mut d = list(None);
    d.get_mut("ProfileMetadata")
        .unwrap()
        .as_dictionary_mut()
        .unwrap()
        .insert("org.example.custom".into(), V::Dictionary(metadata()));
    assert_eq!(classify(&d), State::Conflict);
    let mut d = list(None);
    d.insert(
        "OrderedIdentifiers".into(),
        V::Array(vec!["org.example.unrelated".into()]),
    );
    assert_eq!(classify(&d), State::Absent);
    d.insert(
        "OrderedIdentifiers".into(),
        V::Array(vec![
            "org.example.unrelated".into(),
            "org.example.unrelated".into(),
        ]),
    );
    assert_eq!(classify(&d), State::Conflict);
}
