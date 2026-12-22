// SPDX-License-Identifier: Apache-2.0
// LiteSVM configuration, offsets and instruction encoding adapted from the
// Percolator svm-runner at 923aafc. This is an offline program comparison.

use litesvm::LiteSVM;
use solana_account::Account;
use solana_address::Address;
use solana_clock::Clock;
use solana_instruction::{AccountMeta, Instruction};
use solana_keypair::Keypair;
use solana_message::Message;
use solana_signer::Signer;
use solana_transaction::Transaction;
use std::path::Path;

const MKT_SIZE: usize = 464;
const MKT_ORACLE_AUTH: usize = 48;
const MKT_MARK_PRICE: usize = 80;
const MKT_LAST_ORACLE_SLOT: usize = 88;
const MKT_MAX_MOVE_BPS: usize = 160;
const MKT_OI_LONG: usize = 208;
const MKT_OI_SHORT: usize = 216;
const MKT_RAW_BASIS_LONG: usize = 224;
const MKT_RAW_BASIS_SHORT: usize = 232;
const MKT_K_LONG: usize = 256;
const MKT_K_SHORT: usize = 264;
const MKT_FUNDING_CFG: usize = 344;
const MKT_PREMIUM_EWMA: usize = 352;

fn set_slot(svm: &mut LiteSVM, slot: u64) {
    let mut clock: Clock = svm.get_sysvar();
    clock.slot = slot;
    svm.set_sysvar(&clock);
    svm.expire_blockhash();
}

fn ix_update_oracle(
    prog: Address,
    mkt: Address,
    oracle_auth: Address,
    new_price: u64,
    fund_sign: u8,
    fund_e6: u64,
) -> Instruction {
    let mut data = vec![0u8; 18];
    data[0] = 4;
    data[1..9].copy_from_slice(&new_price.to_le_bytes());
    data[9] = fund_sign;
    data[10..18].copy_from_slice(&fund_e6.to_le_bytes());
    Instruction {
        program_id: prog,
        accounts: vec![
            AccountMeta::new(mkt, false),
            AccountMeta::new_readonly(oracle_auth, true),
        ],
        data,
    }
}

fn mainnet_svm() -> LiteSVM {
    use agave_feature_set::*;
    let mut features = LiteSVM::mainnet_feature_set();
    for (gate, slot) in [
        (virtual_address_space_adjustments::ID, 473_472_000),
        (account_data_direct_mapping::ID, 473_904_000),
        (direct_account_pointers_in_program_input::ID, 476_064_000),
        (enable_sha512_syscall::ID, 476_496_000),
        (set_lamports_per_byte_to_2575::ID, 479_520_000),
        (disable_sbpf_v0_v1_v2_deployment::ID, 479_952_000),
    ] {
        features.activate(&gate, slot);
    }
    assert_eq!(features.active().len(), 258);
    LiteSVM::default()
        .with_feature_set(features)
        .with_builtins()
        .with_lamports(1_000_000_000_000_000)
        .with_sysvars()
        .with_feature_accounts()
        .with_default_programs()
        .with_sigverify(true)
        .with_blockhash_check(true)
}

// Offline differential runner. The account ABI, program loader and feature set come from svm-runner.
const ZERO: u64 = 1u64 << 62;
const BASE: u64 = 100_000_000;
const LAST: u64 = 100;
const UNIT: u64 = 1_000_000;

#[derive(Clone, Copy)]
struct Sample {
    tag: &'static str,
    px: u64,
    sign: u8,
    funding: u64,
    dt: u64,
    cfg: u64,
    oi: [u64; 4],
    k: [u64; 2],
    premium: u64,
    ok: bool,
}
fn sample(tag: &'static str, change: i64, sign: u8, funding: u64) -> Sample {
    Sample {
        tag,
        px: BASE.checked_add_signed(change).unwrap(),
        sign,
        funding,
        dt: 200,
        cfg: (100 << 32) | (1_000 << 48),
        oi: [UNIT; 4],
        k: [ZERO + 7000, ZERO - 4100],
        premium: ZERO + 1000,
        ok: true,
    }
}
fn fixture(c: Sample, owner: Address, auth: Address) -> Account {
    let mut data = vec![0u8; MKT_SIZE];
    data[..4].copy_from_slice(&0x50544B4Du32.to_le_bytes());
    data[MKT_ORACLE_AUTH..MKT_ORACLE_AUTH + 32].copy_from_slice(auth.as_ref());
    for (off, v) in [
        (MKT_MARK_PRICE, BASE),
        (MKT_LAST_ORACLE_SLOT, LAST),
        (MKT_MAX_MOVE_BPS, 100),
        (MKT_OI_LONG, c.oi[0]),
        (MKT_OI_SHORT, c.oi[1]),
        (MKT_RAW_BASIS_LONG, c.oi[2]),
        (MKT_RAW_BASIS_SHORT, c.oi[3]),
        (MKT_K_LONG, c.k[0]),
        (MKT_K_SHORT, c.k[1]),
        (MKT_FUNDING_CFG, c.cfg),
        (MKT_PREMIUM_EWMA, c.premium),
    ] {
        data[off..off + 8].copy_from_slice(&v.to_le_bytes());
    }
    Account {
        lamports: 100_000_000,
        data,
        owner,
        executable: false,
        rent_epoch: 0,
    }
}
fn get(a: &Account, off: usize) -> u64 {
    u64::from_le_bytes(a.data[off..off + 8].try_into().unwrap())
}
fn main() {
    let args: Vec<_> = std::env::args().skip(1).collect();
    assert!(args.len() >= 2, "provide two or more ELF paths");
    let (pid, mkt) = (
        Address::new_from_array([83; 32]),
        Address::new_from_array([73; 32]),
    );
    let payer = Keypair::new();
    let oracle = Keypair::new();
    let mut engines: Vec<LiteSVM> = args
        .iter()
        .map(|path| {
            let mut svm = mainnet_svm();
            svm.add_program(pid, &std::fs::read(Path::new(path)).unwrap())
                .unwrap();
            svm.airdrop(&payer.pubkey(), 30_000_000_000).unwrap();
            svm.airdrop(&oracle.pubkey(), 10_000_000_000).unwrap();
            svm
        })
        .collect();
    // Focused cases cover cancellation, sign changes, funding limits and error paths.
    let mut samples = vec![
        Sample {
            oi: [0; 4],
            ..sample("empty flat", 0, 0, 0)
        },
        Sample {
            oi: [0; 4],
            ..sample("empty snap", 5_000_000, 0, 0)
        },
        sample("flat", 0, 0, 0),
        sample("up cancels", 1234, 0, 1234),
        sample("down cancels", -1234, 1, 1234),
        sample("up net +1", 1235, 0, 1234),
        sample("down net -1", -1235, 1, 1234),
        sample("up flips", 1233, 0, 1234),
        sample("down flips", -1233, 1, 1234),
        sample("fund only +", 0, 1, 1234),
        sample("fund only -", 0, 0, 1234),
        sample("up adds", 1000, 1, 77),
        sample("down adds", -1000, 0, 77),
        sample("funding cap", 0, 0, 2777),
        Sample {
            cfg: 0,
            ..sample("disabled", 0, 0, 0)
        },
        Sample {
            oi: [UNIT, UNIT, UNIT * 2, UNIT * 3],
            ..sample("both round", 101, 1, 2)
        },
        Sample {
            k: [u64::MAX, 0],
            ..sample("neutral edge", 0, 0, 0)
        },
        Sample {
            ok: false,
            dt: 0,
            ..sample("same slot", 0, 0, 0)
        },
        Sample {
            ok: false,
            ..sample("over cap", 0, 0, 2778)
        },
        Sample {
            ok: false,
            ..sample("price clamp", 1_000_001, 0, 0)
        },
        Sample {
            ok: false,
            ..sample("bad sign", 0, 2, 0)
        },
        Sample {
            ok: false,
            cfg: 0,
            ..sample("fund disabled", 0, 0, 10)
        },
        Sample {
            ok: false,
            oi: [0; 4],
            ..sample("empty funded", 0, 1, 20)
        },
        Sample {
            ok: false,
            k: [u64::MAX, 0],
            ..sample("k add overflow", 1, 0, 0)
        },
        Sample {
            ok: false,
            k: [ZERO, 0],
            ..sample("k sub underflow", 1, 0, 0)
        },
    ];
    let focus = samples.len();
    // Independent grid of 2 signs × 7 funding amounts × 13 moves × 3 bases.
    for sign in 0..=1 {
        for f in [0u64, 1, 255, 256, 1234, 2776, 2777] {
            for offset in [
                -10000, -2777, -1234, -256, -255, -1, 0, 1, 255, 256, 1234, 2777, 10000,
            ] {
                for basis in [
                    [UNIT; 4],
                    [UNIT, UNIT, UNIT + 3, UNIT + 19],
                    [UNIT, UNIT, 0, 0],
                ] {
                    samples.push(Sample {
                        oi: basis,
                        ..sample("grid", offset, sign, f)
                    });
                }
            }
        }
    }
    let columns = (0..args.len())
        .map(|i| format!("cu_{i}"))
        .collect::<Vec<_>>()
        .join(",");
    println!("case,success,net,{columns}");
    let mut passed = 0;
    let mut zero = 0;
    for (idx, c) in samples.iter().copied().enumerate() {
        let src = fixture(c, pid, oracle.pubkey());
        let mut results = vec![];
        for svm in &mut engines {
            svm.set_account(mkt, src.clone()).unwrap();
            set_slot(svm, LAST + c.dt);
            let ix = ix_update_oracle(pid, mkt, oracle.pubkey(), c.px, c.sign, c.funding);
            let tx = Transaction::new(
                &[&payer, &oracle],
                Message::new(&[ix], Some(&payer.pubkey())),
                svm.latest_blockhash(),
            );
            let outcome = svm.send_transaction(tx);
            assert_eq!(
                outcome.is_ok(),
                c.ok,
                "{} case {}: {:?}",
                c.tag,
                idx,
                outcome.as_ref().err()
            );
            let (code, cu) = match outcome {
                Ok(r) => ("OK".to_owned(), r.compute_units_consumed),
                Err(f) => (format!("{:?}", f.err), f.meta.compute_units_consumed),
            };
            let account = svm.get_account(&mkt).unwrap();
            if !c.ok {
                assert_eq!(account, src, "rejected case {} changed state", idx);
            }
            results.push((code, account, cu));
        }
        for res in &results[1..] {
            assert_eq!(res.0, results[0].0, "return code at {}", idx);
            assert_eq!(res.1, results[0].1, "market at {}", idx);
        }
        let signed = c.px as i64 - BASE as i64
            + if c.sign == 1 {
                c.funding as i64
            } else {
                -(c.funding as i64)
            };
        if c.ok {
            passed += 1;
            let dst = &results[0].1;
            assert_eq!(get(dst, MKT_MARK_PRICE), c.px);
            assert_eq!(get(dst, MKT_LAST_ORACLE_SLOT), LAST + c.dt);
            if signed == 0 {
                zero += 1;
                assert_eq!(get(dst, MKT_K_LONG), c.k[0]);
                assert_eq!(get(dst, MKT_K_SHORT), c.k[1]);
                let prem = if c.oi == [0; 4] {
                    ZERO
                } else if c.cfg == 0 {
                    c.premium
                } else {
                    ZERO + 800
                };
                assert_eq!(get(dst, MKT_PREMIUM_EWMA), prem);
            }
            if c.oi == [UNIT; 4] {
                assert_eq!(
                    get(dst, MKT_K_LONG),
                    c.k[0].checked_add_signed(signed * 10_000).unwrap()
                );
                assert_eq!(
                    get(dst, MKT_K_SHORT),
                    c.k[1].checked_add_signed(-signed * 10_000).unwrap()
                );
            }
        }
        println!(
            "{}-{},{},{},{}",
            if idx < focus { c.tag } else { "grid" },
            idx,
            c.ok,
            signed,
            results
                .iter()
                .map(|v| v.2.to_string())
                .collect::<Vec<_>>()
                .join(",")
        );
    }
    eprintln!("{} cases passed, {} accepted ({} zero), {} rejected. Identical result codes and market accounts across {} builds.",samples.len(),passed,zero,samples.len()-passed,engines.len());
}
