use msi::{
    Column as C, Insert, Package, PackageType, Value,
    Value::{Int as I, Null as N},
};
use std::fs::File;
fn s(v: &str) -> Value {
    Value::Str(v.into())
}
fn k(v: &str) -> C {
    C::build(v).primary_key().string(72)
}
fn f(v: &str) -> C {
    C::build(v).nullable().string(255)
}
fn i(v: &str) -> C {
    C::build(v).nullable().int16()
}
fn main() -> std::io::Result<()> {
    let mut p = Package::create(
        PackageType::Installer,
        File::options()
            .read(true)
            .write(true)
            .create(true)
            .truncate(true)
            .open(
                std::env::args()
                    .nth(1)
                    .expect("Expected a destination MSI path"),
            )?,
    )?;
    let sum = p.summary_info_mut();
    sum.set_arch("Intel");
    sum.set_title("Installation Database");
    sum.set_subject("StepUp Proof");
    sum.set_author("StepUp");
    sum.set_uuid(uuid::Uuid::parse_str("23740262-1951-49e6-b325-3e11c90e7132").unwrap());
    sum.set_word_count(0);
    macro_rules! table {
        ($name:expr,$columns:expr,$rows:expr) => {{
            p.create_table($name, $columns)?;
            p.insert_rows(Insert::into($name).rows($rows))?;
        }};
    }
    table!(
        "Property",
        vec![k("Property"), f("Value")],
        vec![
            ("ProductName", "StepUp Proof"),
            ("ProductCode", "{8F1D14B3-E234-4B92-B771-65158D613E52}"),
            ("ProductVersion", "1.0.0"),
            ("ProductLanguage", "1033"),
            ("Manufacturer", "StepUp"),
            ("INSTALLLEVEL", "1")
        ]
        .iter()
        .map(|(a, b)| vec![s(a), s(b)])
        .collect()
    );
    table!(
        "Directory",
        vec![k("Directory"), f("Directory_Parent"), f("DefaultDir")],
        vec![
            vec![s("TARGETDIR"), N, s("SourceDir")],
            vec![s("DesktopFolder"), s("TARGETDIR"), s(".")]
        ]
    );
    table!(
        "Feature",
        vec![
            k("Feature"),
            f("Feature_Parent"),
            f("Title"),
            f("Description"),
            i("Display"),
            i("Level"),
            f("Directory_"),
            i("Attributes")
        ],
        vec![vec![s("Main"), N, s("Proof"), N, I(1), I(1), N, I(0)]]
    );
    table!(
        "Component",
        vec![
            k("Component"),
            f("ComponentId"),
            f("Directory_"),
            i("Attributes"),
            f("Condition"),
            f("KeyPath")
        ],
        vec![vec![
            s("Proof"),
            s("{3BC9CC40-BA62-4563-897D-CE04A7146191}"),
            s("DesktopFolder"),
            I(4),
            N,
            s("Flag")
        ]]
    );
    table!(
        "FeatureComponents",
        vec![k("Feature_"), k("Component_")],
        vec![vec![s("Main"), s("Proof")]]
    );
    table!(
        "Registry",
        vec![
            k("Registry"),
            i("Root"),
            f("Key"),
            f("Name"),
            f("Value"),
            f("Component_")
        ],
        vec![vec![
            s("Flag"),
            I(1),
            s(r"Software\StepUpProof"),
            s("Installed"),
            s("yes"),
            s("Proof")
        ]]
    );
    table!(
        "Shortcut",
        vec![
            k("Shortcut"),
            f("Directory_"),
            f("Name"),
            f("Component_"),
            f("Target"),
            f("Arguments"),
            f("Description"),
            i("Hotkey"),
            f("Icon_"),
            i("IconIndex"),
            i("ShowCmd"),
            f("WkDir")
        ],
        vec![vec![
            s("StartProof"),
            s("DesktopFolder"),
            s("MSIPROOF|MSI Proof"),
            s("Proof"),
            s("[SystemFolder]cmd.exe"),
            s(r"/d /c echo msi-ok>C:\stepup-msi-proof.txt"),
            N,
            N,
            N,
            N,
            I(1),
            N
        ]]
    );
    table!(
        "InstallExecuteSequence",
        vec![k("Action"), f("Condition"), i("Sequence")],
        [
            "CostInitialize",
            "FileCost",
            "CostFinalize",
            "InstallValidate",
            "InstallInitialize",
            "ProcessComponents",
            "CreateShortcuts",
            "WriteRegistryValues",
            "RegisterUser",
            "RegisterProduct",
            "PublishFeatures",
            "PublishProduct",
            "InstallFinalize"
        ]
        .iter()
        .enumerate()
        .map(|(idx, a)| vec![s(a), N, I((idx as i32 + 1) * 100)])
        .collect()
    );
    p.flush()
}
