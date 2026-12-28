use std::io::BufRead;

fn main() {
    // Keep both secrets out of the process arguments and environment.
    let mut line = String::new();
    std::io::stdin().read_line(&mut line).expect("read login");
    let (token, password): (String, String) = serde_json::from_str(&line).expect("invalid login");
    let login = [
        format!("--link-token={token}"),
        format!("--basic-auth-password={password}"),
    ];

    // The app owns the only writer. A crash or force quit must also stop sharing.
    std::thread::spawn(|| {
        for line in std::io::stdin().lock().lines().map_while(Result::ok) {
            if let Ok(id) = line.parse() {
                voxl::disconnect_client(id);
            }
        }
        std::process::exit(0);
    });
    voxl::run(std::env::args().skip(1).chain(login));
}
