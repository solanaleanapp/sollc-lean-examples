use pinocchio_token_2022::state::TokenMetadataExtension;

fn put(data: &mut Vec<u8>, value: &[u8]) {
    data.extend_from_slice(&(value.len() as u32).to_le_bytes());
    data.extend_from_slice(value);
}

#[test]
fn resume_matrix() {
    let fields = [
        "", "v", "東京", "café", "a\0b", "💙", "k", "v", "a key with spaces",
    ];
    let mut checked = 0;
    let mut wrong_keys = 0;
    let mut wrong_values = 0;
    let mut wrong_valid = 0;
    let mut prefix_failures = 0;
    let mut expected = include_str!("expected.csv").lines();
    for count in 0u32..=16 {
        for bad in 0..=count * 2 {
            // bad == 2 * count denotes an entirely valid sequence.
            let mut data = vec![0u8; 76];
            data.extend_from_slice(&count.to_le_bytes());
            for j in 0..count * 2 {
                let field = fields[j as usize % fields.len()].as_bytes();
                put(&mut data, if j == bad { &[0xff] } else { field });
            }
            let metadata = TokenMetadataExtension::from_bytes(&data).unwrap();
            let mut actual = metadata.additional_metadata();
            let line = expected.next().expect("missing Lean model row");
            let mut columns = line.split(',');
            let mut number = || columns.next().unwrap().parse::<u32>().unwrap();
            assert_eq!((number(), number()), (count, bad));
            let first_absent = number() as usize;
            assert_eq!(columns.next(), None);
            for j in 0..first_absent {
                let pair = (
                    fields[2 * j % fields.len()],
                    fields[(2 * j + 1) % fields.len()],
                );
                if actual.next() != Some(pair) {
                    prefix_failures += 1;
                }
            }
            let mut resumed = false;
            for _ in 0..count + 3 {
                if actual.next().is_some() {
                    resumed = true;
                }
            }
            if resumed {
                if bad == 2 * count {
                    wrong_valid += 1;
                } else if bad % 2 == 0 {
                    wrong_keys += 1;
                } else {
                    wrong_values += 1;
                }
            }
            checked += 1;
        }
    }
    assert_eq!(expected.next(), None);
    println!(
        "cases={checked} valid={wrong_valid} key={wrong_keys} value={wrong_values} \
         prefix={prefix_failures}"
    );
    assert_eq!(
        (checked, wrong_valid, wrong_keys, wrong_values, prefix_failures),
        (289, 0, 0, 0, 0)
    );
}
