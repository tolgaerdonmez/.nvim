fn double(value: u32) -> u32 {
    let result = value * 2;
    assert!(result >= value);
    result
}

fn main() {
    let start = 21;
    let answer = double(start);
    println!("answer {answer}");
}

#[cfg(test)]
mod tests {
    use super::double;

    #[test]
    fn small() {
        assert_eq!(double(1), 2);
    }

    mod large {
        use super::double;

        #[test]
        fn one_hundred() {
            let value = 100;
            let total = double(value);
            assert_eq!(total, 200);
        }
    }
}
