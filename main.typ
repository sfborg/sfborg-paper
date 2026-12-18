#import "template/lib.typ": article, author-meta
#import "sf-figure.typ": sf-figure
#import "harvester-figure.typ": harvester-figure
#import "gndb-figure.typ": gndb-figure

#let ver-go = "v1.27"
#let ver-sfga = "v0.5.1" 
#let ver-sflib = "v0.6.2"
#let ver-sf = "v0.3.1"
#let ver-harv = "v0.2.2"
#let ver-hive = "v0.0.1"
#let ver-gndb = "v0.1.4"
#let gap = text(fill: red, font: "DejaVu Sans Mono", fallback: false)[✗]

#show: article.with(
  title: "SFBorg: a SQLite-based biodiversity data exchange ecosystem",
  authors: (
    "Dmitry Mozzherin": author-meta("AFF1", email: "mozzheri@illinois.edu"),
    "Geoffrey Ower": author-meta("AFF1"),
  ),
  affiliations: ("AFF1": "University of Illinois at Urbana-Champaign, Champaign, USA"),

  abstract: [ *Background:* Sharing biodiversity datasets among organizations and infrastructures depends on common exchange formats, e.g., Darwin Core Archive
  (DwCA), Darwin Core Data Package (DwC-DP), or the Catalogue of Life Data Package (ColDP).
  These formats usually bundle multiple CSV, JSON, or XML files into a single compressed archive.
  While widely adopted, this approach has a fundamental limitation: the data is not easily usable without first being imported into an application, and with no data integrity enforcement, import errors are silent.
  The resulting data corruption creates significant problems for every downstream recipient, requiring each to handle data validation and error correction.
  Each infrastructure also independently implements its own data validation rules, often interpreting the standards differently so that a dataset imported successfully into one infrastructure is not guaranteed to import into others without substantial manual editing.
  There is also no standard mechanism to detect what has changed between two successive releases of the same dataset.

    *New information:* We introduce SFBorg, a SQLite-based ecosystem for biodiversity dataset development and exchange centered on the Species File Group Archive (SFGA) schema.
  An SFGA is a self-contained SQLite database in a single file, allowing recipients to query and modify data immediately using standard SQL tools — no import step required.
  Applications can also directly use SFGA as a database backend.
  Validation rules are kept separate from the software: `gsvalidator`, a new generic schema validator library for SQLite databases, reads validation rules declared in JSON and bundled into rulesets.
  Standards bodies and infrastructures can publish their data validation rulesets, so that data providers can check a dataset against shared rules prior to submission.
  The ecosystem currently includes: `sf`, a universal converter between DwCA, ColDP, and other formats, which also computes data diffs between two SFGA archives to identify added, modified, or removed scientific names; `harvester`, for ingesting non-standard or legacy data sources; `hive`, an SFGA viewer and editor; and `gndb`, which loads SFGA archives directly into the GNverifier PostgreSQL database.
  Shared functionality is centralized in the `gsvalidator` and `sflib` libraries, reducing duplication and lowering the cost of adding new tools.
  SFBorg is already in production use within Species File Group.
  All code is open source and available on GitHub under the MIT license.
  #v(1em) ],
  keywords: (
    "biodiversity informatics",
    "checklist",
    "SQLite",
    "data format",
    "taxonomic data",
    "data conversion",
    "data manipulation",
  ),
)
//#set cite(style: "pensoft") #show link: underline



= Introduction

Biodiversity projects routinely manage thousands, millions, or even billions of records.
The resulting datasets are commonly shared with researchers, organizations such as the Global Biodiversity Information Facility (GBIF) @gbif and the Integrated Taxonomic Information System (ITIS) @itis, checklist aggregators such as the Catalogue of Life (CoL) @col and Global Names @globalnames-web, and nomenclatural authorities such as the International Plant Names Index (IPNI) @ipni and ZooBank @zoobank.

Standards developed under the auspices of Biodiversity Information Standards
(TDWG) @tdwg greatly simplify data exchange. Darwin Core Archive (DwCA) is the
workhorse format for supplying GBIF with checklist and occurrence data; openly published DwCA archives allow anyone to ingest these datasets for a wide variety of purposes.
The Catalogue of Life Data Package (ColDP) standard @coldp, developed jointly by CoL and GBIF, enables taxonomists to contribute their systematics work to CoL, helping to build a comprehensive list of all known species on Earth.

Despite the advantages these standards offer, they are not without limitations.
A shared dataset is typically a compressed archive containing a collection of XML, JSON, and CSV files.
Such archives are effectively "inert": their contents cannot be queried or modified until they are imported into a database.
The creation of exchange archives is also error-prone.
Providers must ensure that all field names are correct, that every row contains the right number of items, that delimiter characters in CSV files are properly escaped, and that all data uses UTF-8 encoding.
Importing a dataset involves several parsing steps, any of which may fail or produce incorrect results when the archive contains inconsistencies.
Such errors must then be resolved by the recipient, and the imported data may not faithfully represent the original.
Furthermore, when a dataset is released multiple times there is no standard mechanism to identify what has changed between successive versions.

In this paper we propose a different approach: representing an exchange standard as a SQLite database.
SQLite is an exception to the general rule that database files make poor archival targets.
The SQLite binary format and its SQL representation have been stable for more than twenty years and are committed to remaining backward-compatible until at least the year 2050.
Because a database and its SQL backup each consist of a single file, sharing is straightforward.
The format is so well regarded that the United States Library of Congress designates SQLite as an archival standard @SQLite3LOC, alongside XML and JSON.
SQLite is a high-performance, locally accessible database that scales to terabytes, covering the vast majority of biodiversity datasets in practice.
It is supported by well-maintained libraries in every major programming language, and it is pre-installed on virtually all modern computers and mobile devices.
A dataset delivered as a SQLite file is immediately
"active": recipients can query and modify it directly, without any import step.
A stable, schema-defined archive also enables a wide variety of applications to use it directly as their database backend, and applications written in different programming languages can interoperate through their respective SQLite bindings.
Because the schema is built on the foundation of existing standards, all fields and controlled vocabularies are defined, which reduces the risk of semantic and structural inconsistencies.

Species File Group (SFG) of the Illinois Natural History Survey at the University of Illinois participates in three major biodiversity informatics projects: TaxonWorks @taxonworks, a taxonomic workbench and virtual research environment; the Catalogue of Life @col, an aggregator aiming to build a comprehensive checklist of all known species; and Global Names Architecture @globalnames-web, a suite of tools for scientific names.
We developed the SFBorg project to consolidate standardizing datasets from diverse sources and to streamline data exchange among SFG projects.
Rather than the conventional XML, JSON, or CSV formats, SFBorg defines its exchange standard as an SQLite schema.
This design allows datasets to be explored and modified via SQL without any prior import step, and supports a growing ecosystem of applications that use SFGA archives directly as their database backend.
The SFBorg project comprises the SFGA SQLite schema, the `sflib` shared library that encapsulates the functionality required to convert archives to and from SFGA, and several applications that use an SFGA file as their primary database.

In this paper we describe the SFBorg project and its components: the SFGA schema and its suite of SFGA-powered applications.

= Project Description

At the heart of SFBorg is the Species File Group Archive (SFGA): a single, self-contained SQLite database file that serves simultaneously as the exchange unit and as a live, queryable database.
Unlike conventional archive formats that bundle static CSV, JSON, or XML files, an SFGA file is immediately accessible via any SQL client or SQLite-aware library — the dataset and its query interface travel together.
This design positions SFGA as a practical answer to the limitations of inert archive formats: recipients can inspect, filter, and transform a dataset the moment they receive it, without any import pipeline.

The ecosystem around SFGA currently consists of four applications: 1) `sf` is a universal converter: it reads biodiversity data from DwCA, ColDP, CSV files where fields are defined according to DwCA or ColDP terms, or simply from lists of scientific names, normalizes them into SFGA, and can re-export SFGA files as all these formats.
It also computes diffs between two SFGA versions of data, identifying added, modified, and removed scientific names.
2) `harvester` handles sources that cannot be processed generically by `sf` — non-standard or legacy datasets that require bespoke parsing and normalization logic.
3) `hive` is a taxonomic viewer and editor that uses SFGA as a backend database.
4) `gndb` loads an SFGA archive directly into the PostgreSQL database schema used by GNverifier, completing the pipeline at the downstream end. It can be used to run a custom version of GNverifier with the ability to load any desired sources for scientific name verification workflows.
All four tools are built on `sflib`, a shared Go library that encapsulates core SFGA functionality and prevents duplication of conversion, diff, modification, and normalization logic across the ecosystem.
The overall data flow is: _ingest_ (`sf` / `harvester`) → _normalize_ to SFGA → _edit_ (`hive`) → _diff_ (`sf`) → _export or load_ (`sf` / `gndb`).

SFBorg is in active production use.
Over 10% of Catalogue of Life datasets are produced using `harvester` to convert the data and  `sf` to generate ColDP archives after which they are assembled into the CoL global checklist.
Global Names relies on `gndb` as its sole mechanism for updating the taxonomic data in its GNverifier PostgreSQL database.
A third production workflow is under active development: `sf` is being extended to convert flat taxonomic classifications — datasets that list taxa without explicit identifiers or parent–child relationships — into a proper parent/child hierarchy with generated identifiers.
This capability is intended to support the migration of taxonomist-curated datasets into TaxonWorks, lowering the barrier for taxonomists to curate their data in a virtual research environment.
Although the SFGA schema is still maturing and may undergo significant revision if limitations are encountered, it uses semantic versioning with migrations to upgrade archives with an older version of SFGA to the latest version.

SFBorg was created by the Species File Group (SFG) at the Illinois Natural History Survey, University of Illinois at Urbana-Champaign, to serve the data-exchange needs of its three main projects: TaxonWorks, Catalogue of Life, and Global Names.
All components of the ecosystem are released under the MIT license and hosted on GitHub; we hope the SFBorg ecosystem will also be useful to the broader community, and contributions are welcome.

Looking ahead, the SFBorg team sees SFGA not merely as a pipeline format but as a stable platform for a broader class of applications — analogous to the role that stable document/spreadsheet formats play in enabling diverse editors, viewers, and collaboration workflows.
A normalized, SQL-queryable schema for biodiversity data could support a universal taxonomic editor (`hive` is a prototype), where any SFGA-aware application can open any checklist file without a server setup; a web-based viewer that makes a taxonomist's life work publicly accessible the moment data are converted; diff-based peer review, where reviewers annotate semantic changes between two SFGA versions much as tracked changes work in a word processor; offline field tools that carry a working checklist on a tablet and synchronize changes back via the existing diff mechanism; direct data publication as citable packages in repositories such as Zenodo or Dryad; and AI-assisted workflows, where the SQL interface allows natural-language queries over a checklist without custom integration.


= Web Location (URIs)

#figure(
  placement: none, caption: [Web locations of SFBorg components.], table(
    columns: (auto, 1fr),
    stroke: 0.5pt,
    [*SFBorg*], [https://github.com/sfborg],
    [*SFGA schema*], [https://github.com/sfborg/sfga],
    [*SFlib*], [https://github.com/sfborg/sflib],
    [*SF (converter)*], [https://github.com/sfborg/sf],
    [*Harvester*], [https://github.com/sfborg/harvester],
    [*Hive*], [https://github.com/sfborg/hive],
    [*GNdb*], [https://github.com/gnames/gndb],
  ),
) <web-locations>


= Technical Specification

#figure(
  placement: none, caption: [SFBorg project specifications at the moment of publication], table(
    columns: (auto, 1fr),
    stroke: 0.5pt,
    [*Programming language*], [Go #ver-go],
    [*Archive format*], [SQLite 3],
    [*Interface*], [Command-line interface (all tools); Go library (sflib)],
    [*Standards*], [Darwin Core, Catalogue of Life Data Package],
    [*Operating system*], [Linux, macOS, Windows (cross-platform via Go)],
    [*License*], [MIT License],
    [*SFGA schema version*], [#ver-sfga],
    [*SF version*], [#ver-sf],
    [*harvester version*], [#ver-harv],
    [*hive version*], [#ver-hive],
    [*gndb version*], [#ver-gndb],
    [*sflib version*], [#ver-sflib],
  ),
) <specifications>

= Repository

Source code for all components is openly available as shown in @web-locations.
Versioned releases are archived in Zenodo to ensure long-term availability and citability.
Each repository contains a `go.mod` file listing Go module dependencies.

= Usage License

All components of the SFBorg ecosystem are released under the MIT License.
The full license text is available in the `LICENSE` file in each repository.

= Implementation

The SFBorg implementation consists of three layers: the SFGA SQLite schema that defines the exchange format, the `gsvalidator` and `sflib` libraries, and a suite of applications — `sf`, `harvester`, `hive`, and `gndb` — that produce, consume, and transform SFGA archives. In contrast with traditional checklists that require importing into a spreadsheet application or database to be useful, an SFGA file _is_ the database — recipients can open it in any SQLite-compatible client, run queries, and modify records the moment they receive it, with no import step and no risk of silent data corruption from import parsing errors.


== Schema


=== Design

SFGA is a SQLite schema for biodiversity taxonomic and nomenclatural data, published as `schema.sql`, a plain-text SQL dump @mozzherin_ower_2026_sfga.
We chose ColDP as the starting point because its entity model is the closest existing standard to a normalized relational design.
Every ColDP field is present in SFGA and carries the same semantics, so a round-trip conversion between the two formats is lossless for ColDP-conformant data.
The schema extends ColDP with fields required for lossless migration among the two SFG projects: the Catalogue of Life, and Global Names.
TaxonWorks, which models taxa through rich ontologies, will require additional changes to the schema.
The schema update to cover DwC-DP standard is planned for a near future.

SFGA follows semantic versioning.
The current release is #ver-sfga.
The leading zero signals that the schema is still maturing: any minor-version increment
(e.g. v0.5 → v0.6) may introduce breaking changes. Once the schema has
stabilized across all production workflows it will be released as v1.0.0, after which backward compatibility will be maintained.
The schema is updated by adding required changes to the `schema.sql` file.

=== Data tables

SFGA #ver-sfga contains the following data tables (controlled-vocabulary tables are listed separately below):

#figure(
  placement: none, caption: [SFGA data tables in #ver-sfga], table(
    columns: (auto, 1fr),
    stroke: 0.5pt,
    [*Table*], [*Content*],
    [`version`], [Schema version of this archive],
    [`metadata`], [Dataset-level provenance and descriptive metadata],
    [`contact`], [Contact persons for the dataset],
    [`creator`], [Dataset creators (for citation)],
    [`editor`], [Dataset editors],
    [`publisher`], [Publishing organization],
    [`contributor`], [Additional contributors],
    [`source`], [Source datasets referenced by this archive],
    [`author`], [Biographical records of nomenclatural authors],
    [`reference`], [Bibliographic references],
    [`name`], [Scientific names (parsed and unparsed fields)],
    [`taxon`], [Accepted taxa with full classification hierarchy],
    [`synonym`], [Synonyms linked to accepted taxa],
    [`vernacular`], [Vernacular (common) names],
    [`name_relation`], [Nomenclatural relationships between names],
    [`type_material`], [Type specimen records],
    [`distribution`], [Geographic distribution records],
    [`media`], [Images and other media linked to taxa],
    [`treatment`], [Taxon treatment documents],
    [`species_estimate`], [Estimated species counts per taxon],
    [`taxon_property`], [Arbitrary key–value properties for taxa],
    [`species_interaction`], [Ecological interactions between taxa],
    [`taxon_concept_relation`],
    [Sets-theoretic relationships between taxon concepts],

    [`name_match`], [Pre-computed name-matching results],
  ),
) <sfga-tables>

=== Column namespaces

Every column name is prefixed with a namespace token that identifies the vocabulary it belongs to.
This makes the origin of each field explicit and allows tools to process only the namespaces they understand while ignoring the rest.
The four current namespaces are:

#figure(
  placement: none, caption: [Column namespace prefixes used in SFGA.], table(
    columns: (auto, auto, 1fr),
    stroke: 0.5pt,
    [*Prefix*], [*Vocabulary*], [*Notes*],
    [`col__`],
    [Catalogue of Life Data Package],
    [Primary vocabulary; all ColDP fields are present],

    [`gn__`], [Global Names], [Global Names-related fields],
    [`sf__`], [Species File], [Fields used by several SFG projects],
    [`tw__`], [TaxonWorks], [TaxonWorks-related fields],
  ),
) <sfga-namespaces>

`col__` terms follow the published ColDP specification @coldp.

=== Controlled vocabularies

Controlled vocabularies are implemented as read-only tables with hardcoded values, following ColDP conventions where applicable.
For example, the `taxonomic_status` table defines the permitted values for the `col__status_id` column in the `taxon` and `synonym` tables according to ColDP specification:

#figure(
  placement: none, caption: [The `taxonomic_status` controlled vocabulary table (v0.4.2).], table(
    columns: (auto, 1fr),
    stroke: 0.5pt,
    [*Value*], [*Meaning*],
    [`ACCEPTED`], [The taxon is accepted under the relevant code],
    [`PROVISIONALLY_ACCEPTED`], [Accepted pending further review],
    [`SYNONYM`], [A heterotypic or homotypic synonym],
    [`AMBIGUOUS_SYNONYM`],
    [A name that is a synonym of more than one accepted taxon],

    [`MISAPPLIED`],
    [A name used incorrectly in the literature for a different taxon],

    [`BARE_NAME`], [A name published without a formal description],
  ),
) <sfga-taxstatus>

In order to build a complete global checklist of species across all nomenclatural codes, CoL uses simplified nomenclatural terminology that works across codes.
SFBorg follows the terminology used by CoL to be compatible with ColDP.
The next phase of SFBorg development will integrate SFBorg with TaxonWorks and adopt the NOMEN ontology @dmitriev_yoder_nomen, which comprehensively covers all codes.
The NOMEN values will be mapped to the simplified nomenclatural terminology needed for ColDP compatibility.

Other vocabulary tables cover nomenclatural codes, ranks (150+ entries from domain to strain), nomenclatural status, type-specimen status, name relationships, species interactions (50+ ecological interaction types with OBO references), geological time periods (200+ entries), and geographic gazetteers.

== Libraries

There are two independent software libraries in `sfborg` that focus on data validation and data processing.

=== GSvalidator: data validation library

While the SFGA schema can directly enforce data types and referential integrity of foreign keys, the referential integrity checks must be enabled on the SQLite connection and it is also still possible to deviate from the standards by putting invalid text into an SFGA text column.
We developed a new generic SQLite schema validator library, `gsvalidator`, that makes it possible to encode data validation rules in JSON and bundle them into rulesets.
Decoupling data validations from biodiversity informatics software could enable the same data validation rulesets to be shared among infrastructures and built directly into editing tools, both of would facilitate easier data exchange.
Standards bodies could potentially directly distribute data validation rulesets which could help eliminate the data exchange barriers caused by each infrastructure interpreting the data standards differently enough to break importer compatibility.
Without shared data validation rulesets, users spend substantial amounts of time manually editing data to make it importable into a different infrastructure.
An advantage offered by `gsvalidator` is that researchers can also optionally write their own custom rulesets if they need data validations specific to their research domain and rulesets are easily sharable with collaborators.

==== Ruleset structure
Rulesets contain a name, version, description, and list of rules (@ruleset-example).
Each rule has an id, name, and description.
The description could be particularly useful for teaching the validation rules.
The `table_name` and `field_name` indicate the target of the validation rule.
The `validator_type` field indicates the type of rule with 18 different rule types currently supported @validator-types.
Some of the validator types require additional `parameters` like the pattern for a regex rule.
The `conditions` list determines when a rule is applied, and each condition includes the field, operator and value.
To help with prioritization, validation rules can be categorized into the severity levels of error, warn, info and debug.
The debug severity level is intended for developers to provide additional information that can be used to help diagnose issues that might not be problems with the data. 
The `message` field provides the warning or error displayed in software that uses `gsvalidator`.
Rules can optionally be disabled by setting `is_active` to false.

#figure(
  caption: [A sample `gsvalidator` ruleset displaying an example regex rule that checks the species epithet is lowercase. The rule applies only to non-empty `col__specific_epithet` values and then checks the value with the regex pattern. The `...` indicates where additional rules would be added to the list of rules within the ruleset.],
  ```json
  {
    "name": "SFGA ruleset",
    "version": "0.1.0",
    "description": "SFGA data validation rules compatible with Catalogue of Life and ChecklistBank",
    "rules": [
      {
        "rule_id": "clb_uppercase_epithet_specific",
        "rule_name": "Uppercase epithet (specific)",
        "description": "Historically, species epithets derived from proper nouns were often capitalized, but under modern nomenclatural codes species epithets must be all lowercase.",
        "table_name": "name",
        "field_name": "col__specific_epithet",
        "validator_type": "regex",
        "severity": "warn",
        "conditions": [
          { "field": "col__specific_epithet", "operator": "not_equals", "value": "" }
        ],
        "parameters": { "pattern": "^[^\\p{Lu}]+$" },
        "message": "The species epithet must be lowercase (e.g. leo, not Leo).",
        "is_active": true
      },
      ...  # list of additional rules
    ]
  }
  ```,
) <ruleset-example>


#figure(
  placement: none, caption: [`gsvalidator` v0.0.1 validator types.], table(
    columns: (auto, auto, 1fr),
    stroke: 0.5pt,
    [*Scope*], [*Validator type*], [*Checks that*],
    table.cell(rowspan: 7)[Single field],
    [`presence`], [the field has a value],
    [`absence`], [the field is empty],
    [`regex`], [the value matches a regular expression],
    [`length`], [the string length is within limits],
    [`range`], [a number is within limits],
    [`check_digit`], [an identifier's check digit is correct],
    [`balanced_characters`], [brackets and quotes are paired],
    table.cell(rowspan: 5)[Related records],
    [`foreign_key_exists`], [the referenced record exists],
    [`related_field_equals`], [a field on the related record equals a value],
    [`related_field_not_equals`], [a field on the related record differs from a value],
    [`related_field_in_set`], [a field on the related record is in a list],
    [`count_across`], [the number of matching rows in another table is within limits],
    table.cell(rowspan: 5)[Hierarchy],
    [`parent_rank_higher`], [the parent's rank is above the record's rank],
    [`no_self_cycle`], [the parent chain never returns to the record],
    [`ancestor_exists`], [some ancestor matches a condition],
    [`ancestor_field_check`], [ancestors' fields pass ordered checks],
    [`descendant_exists`], [some descendant matches a condition],
    table.cell(rowspan: 1)[Time],
    [`max_age`], [a timestamp is no older than a set age],
  ),
) <validator-types>

==== Usage

`gsvalidator` can be used as a standard Go module dependency:

#raw(block: true, lang: "sh", "go get github.com/sfborg/gsvalidator")

See the `hive` (see below) source code as a primary reference implementation.

The JSON rulesets could also be used by any programming language.
Contributed libraries for other programming languages would be a welcome addition.

==== Limitations

The present rule types were created by porting rulesets from ChecklistBank and TaxonWorks and we have identified some gaps in which adding more rule types could be useful @validator-grid.
However, when we ported the Biodiversity Data Quality (BDQ) @chapman2020bdq @tdwg2026bdq standard's validations to a ruleset, 21 of 24 validations that can be checked with SFGA data alone were expressible with existing data validation rule types.
To cover all validations in BDQ and TaxonWorks, we will have to add rule types for: external authority lookup, point-in-area geometry, calendar-aware date logic, and derived string keys.
Presently, `gsvalidator` does not yet support all comparison operators across related records, derived string keys (for family-group stems, ICZN alternative spellings, and homonym detection), and still needs more flexible matching (negated matches, constant filters, either-of-several relations).
There are also likely data validation rule types we have not yet even considered that might be needed by the broader community and contributions are welcome.

The BDQ, ChecklistBank, and TaxonWorks rulesets are still early drafts.
`gsvalidator` results sometimes do not exactly match the same validation results of infrastructures because of differences in implementation.
However, the validation results are very similar and if data validation issues flagged by `gsvalidator` are corrected, it can aid in substantially reducing or eliminating flagged issues across infrastructures.
Any infrastructures that directly adopt `gsvalidator` rulesets, could benefit from easier data exchange.

#figure(
  placement: none,
  kind: table,
  caption: [`gsvalidator` validator types by what a rule looks at and what it tests.],
  {
    show raw: set text(size: 0.7em)
    table(
      columns: (auto, auto, auto, auto, auto, auto),
      stroke: 0.5pt,
      inset: 4pt,
      align: left + horizon,
      [*Looks at*], [*Exists*], [*Equals or in list*], [*Pattern*], [*Bound*], [*Structure*],
      [Own field],
      [`presence` \ `absence`], [#gap], [`regex`], [`range` \ `length`], [`check_digit` \ `balanced_characters`],
      [One related record],
      [`foreign_key_exists`], [`related_field_equals` \ `related_field_not_equals` \ `related_field_in_set`], [#gap], [#gap], [#gap],
      [Set of related rows],
      [#gap], [#gap], [#gap], [`count_across`], [#gap],
      [Parent chain],
      [`ancestor_exists` \ `descendant_exists`], [`ancestor_field_check`], [#gap], [#gap], [`parent_rank_higher` \ `no_self_cycle`],
      [Time],
      [#gap], [#gap], [#gap], [`max_age`], [#gap],
    )
  },
) <validator-grid>

=== SFlib: data processing library

Without a shared data processing library, every tool in the ecosystem would re-implement the same SFGA read/write logic, format parsers, and normalization routines independently — SFlib eliminates that duplication and ensures that a bug fix or schema change propagates to all tools at once.

==== Package structure

SFlib is a pure-Go library @mozzherin_ower_2026_sflib that requires no CGO and no system-level SQLite installation; all SQLite access goes through the `modernc.org/sqlite` pure-Go driver.
It means that applications developed on the base of SFlib are self-sufficient and do not require SQLite to be present.
Another important dependency is `ariga/atlas` which provides the declarative schema migration.
Dealing with migration consequences in SFlib significantly simplifies maintenance of downstream projects that depend on the library.
SFlib is organized around five format packages, each providing the same `arch.Packager` interface:

#figure(
  placement: none, caption: [SFlib format packages.], table(
    columns: (auto, auto, 1fr),
    stroke: 0.5pt,
    [*Package*], [*Format*], [*Description*],
    [`pkg/sfga`], [SFGA], [Read and write SQLite-based SFGA archives],
    [`pkg/coldp`],
    [ColDP],
    [Read and write Catalogue of Life Data Package ZIP archives],

    [`pkg/dwca`], [DwCA], [Read and write Darwin Core Archive ZIP files],
    [`pkg/xsv`],
    [CSV / TSV / PSV],
    [Read and write delimited-value files with DwC or ColDP column headers; delimiter auto-detected],

    [`pkg/text`],
    [Plain text],
    [Read and write files with one scientific name per line (UTF-8)],
  ),
) <sflib-packages>

==== Public API

All five format packages implement the `arch.Packager` interface:

#raw(
  block: true,
  lang: "go",
  "type Packager interface {
    Fetch(src, dst string) error // retrieve source into a cache directory
    Create(dir string) error // create an empty archive in a cache directory
    Export(out string, zip bool) error // write the cache to an output file
}",
)

Instances are created via package-level factory functions in the root package:

#raw(
  block: true,
  lang: "go",
  "sflib.NewText(opts...)   // plain text: one name per line
sflib.NewXsv(opts...)    // CSV / TSV / PSV
sflib.NewColdp(opts...)  // ColDP
sflib.NewDwca(opts...)   // DwCA
sflib.NewSfga(opts...)   // SFGA",
)

Key configuration options — passed to any factory — include `OptNomCode` (sets the nomenclatural code of a dataset: zoological, botanical, bacterial, …), `OptJobsNum` (sets the level of concurrency: default 5), `OptBatchSize`
(defines number of records processed in a batch: default 50,000),
`OptWithParents` (an option to create a parent/child hierarchy from a flat classification), and `OptLocalSchemaPath` (overrides with a local `schema.sql` file instead of fetching the latest one from GitHub).

Record data flows between packages through the `coldp.NameUsage` and `coldp.Data` types defined in `pkg/coldp`, which serve as the canonical in-memory representation regardless of the source or target format.

==== Schema Migration

One significant difference between getting information from CSV file using a controlled vocabulary terms and querying data from the database is that SQL query must contain only columns that exist in the corresponding tables.
It means that SFLIB can only use a compatible version of SFGA.

To solve this problem we added an automatic migration of the SFGA to the desired version.
It is achieved by using Atlas @atlas library.
The resulting migration is declarative.
SFLIB reads SFGA file, determines the difference of its schema in comparison with required schema and creates SQL queries that synchronize any compatible version of SFGA schema with current one.

SFLIB's Fetch() function checks the schema version of an incoming SFGA file and automatically adjusts it to the current version.
As a result every program that uses Fetch() runs the migration in the background.

Declarative migration works great most of the time.
However if the schema underwent dramatic changes there might be not enough information to calculate the difference between schemas.
If such cases arise while we are approaching the stable v1.0.0 of the schema, we will add older SFGA schema as yet another import format.

We introduced automatic migration in SFGA v0.5.1.
Thus this version is the oldest supported by the migration feature.

==== Usage

`sflib` is consumed as a standard Go module dependency:

#raw(block: true, lang: "sh", "go get github.com/sfborg/sflib")

The primary reference implementation of the library is `sf` (see below).

== Applications

=== SF — Universal Converter and Differ

Biodiversity data comes in multiple formats, and converting between them is not a trivial task; `sf` automates the data interchange — import any supported format, query or transform it as SFGA, then export to any other format.
`sf` also can provide a diff of what changed between two versions of a dataset.
Additionally, the `sf` package migrates older SFGA versions by updating them to the latest schema version.

#figure(
  placement: none, caption: [The functionality of `sf` subcommands.
  *(A)* Universal converter allows to import and export various dataset formats as SFGA.
  *(B)* Calculation of differences between two SFGA files (currently only scientific names are supported).
  *(C)* Schema migration allows to upgrade older backward compatible versions of SFGA to the current version.], sf-figure,
) <sf-figure>

==== Importing data into SFGA

The `sf from` subcommand converts a source file into a pair of SFGA outputs: a plain-text SQL dump (`.sql`) and a ready-to-use binary SQLite database (`.sqlite`) (@sf-figure panel *A*).
Supported input formats are Darwin Core Archive (DwCA), Catalogue of Life Data Package (ColDP), delimiter-separated files with DwC or ColDP headers
(CSV, TSV, PSV), and plain-text name lists. The format is inferred from the
file extension and internal structure; the output path prefix is provided by the user:

#raw(
  block: true,
  lang: "sh",
  "sf from coldp dataset.zip  output/dataset   # ColDP → SFGA
sf from dwca  dataset.zip  output/dataset   # DwCA  → SFGA
sf from xsv   dataset.csv  output/dataset   # CSV   → SFGA
sf from text  names.txt    output/dataset   # names → SFGA",
)

Input can be a local file path or a remote URL; `sf` downloads and caches remote files automatically.
To conserve disk space, there is also an optional flag to compress the SFGA output with the ZIP algorithm.

==== Exporting from SFGA

`sf to` exports an SFGA archive to any of the supported output formats
(@sf-figure panel *A*):

#raw(
  block: true,
  lang: "sh",
  "sf to coldp dataset.sqlite output    # SFGA → ColDP
sf to dwca  dataset.sqlite output    # SFGA → DwCA
sf to xsv   dataset.sqlite output    # SFGA → CSV
sf to text  dataset.sqlite names     # SFGA → plain text",
)

Export automatically converts incoming older SFGA formats to the current version to make it compatible with up-to-date `sflib` code.

==== Comparing datasets

`sf diff` computes a difference between two SFGA files and writes the result as a third SFGA archive that reports which scientific names were added, modified, or removed:

#raw(
  block: true,
  lang: "sh",
  "sf diff v1.sqlite v2.sqlite diff.sqlite",
)

Names are normalized to canonical forms to achieve accurate comparison of different lexical variants of the same name.
`sf diff` can also fuzzy match misspelled names.

==== Migrating schema versions

`sf update` migrates an SFGA file produced by an older schema version to the current schema, preserving all data.
An additional flag converts an flat classification — a list of taxa without explicit parent identifiers — into a proper parent/child hierarchy with generated identifiers (@sf-figure panel *C*):

#raw(
  block: true,
  lang: "sh",
  "sf update old.sqlite output/updated
sf update flat.sqlite output/tree --add-parents",
)

`sf` can be installed via Homebrew (`brew install sf`), by downloading a pre-built binary from the GitHub releases page, or with `go install github.com/sfborg/sf@latest`.

==== Performance

Converting Catalogue of Life XR edition with 8.5 million names and 5.2 million taxa from ColDP to SFGA takes 13.5 minutes on a computer with Intel i9-12900KF 24-core processor.

=== Harvester

Not every biodiversity dataset is published in a standards-based format; many sources distribute data as bespoke database dumps, proprietary spreadsheets, or website content that `sf` cannot handle generically.
`Harvester` fills that gap with hand-written adapters for these sources.

#figure(
  placement: none, caption: [The `harvester get` subcommand converts custom datasets to SFGA.
  Colored non-rectangular shapes represent heterogeneous non-standard datasets; the ellipsis indicates additional sources not shown.], harvester-figure,
) <harvester-figure>

==== Supported sources

Each source is implemented as a Go package under `internal/sources/` and registered with a short label.
The are 23 sources currently included, for example:

#figure(
  placement: none, caption: [Data sources supported by `harvester`.], table(
    columns: (auto, 1fr),
    stroke: 0.5pt,
    [*Label*], [*Source*],
    [`grin`],
    [GRIN (Germplasm Resources Information Network) — plant genetic resources],

    [`ioc`], [IOC World Bird List — ornithological checklist],
    [`itis`], [ITIS (Integrated Taxonomic Information System)],
    [`ncbi`], [NCBI Taxonomy],
    [`paleodb`], [Paleobiology Database],
    [`wikisp`], [Wikispecies],
    [`worldplants`], [World Plants],
  ),
) <harvester-sources>

==== Source adapter interface

Every adapter implements the `data.Convertor` interface and is registered via a `data.DataSet` descriptor that carries a short label, a human-readable name, usage notes, a download URL, and a `ManualSteps` flag for sources whose conversion cannot be fully automated (the `Notes` field must then document the manual steps).
New sources are added by implementing the interface and registering the descriptor; no changes to the core pipeline are required.
All datasets from ChecklistBank can be imported by their adapter, while some of them have their own adapters for convenience.

==== CLI usage

The `harvester list` subcommand prints all registered sources with their labels and IDs.
The `harvester get` subcommand fetches and converts a source by label or list position (@harvester-figure):

#raw(
  block: true,
  lang: "sh",
  "harvester list                      # show registered sources
harvester get itis                   # fetch and convert ITIS
harvester get itis output/itis -z   # compress output as zip
harvester get ioc  -f local.zip     # use a pre-downloaded file",
)

==== Performance

Converting SQLite archive of Integrated Taxonomic Information System with 1 million names and 700 thousand taxa takes 4 minutes on a computer with Intel i9-12900KF 24-core processor.

=== Hive

`hive` is an early prototype of a taxonomic editor that directly uses the SFGA file as a database, enabling SFGA files to be viewed or edited.
It provides 3 interfaces: commandline, terminal user interface (TUI), and web user interface
(WUI).

#raw(
  block: true,
  lang: "sh",
  "hive view dataset.sqlite   # view an SFGA file in the TUI
hive edit dataset.sqlite   # edit an SFGA file in the TUI
hive serve dataset.sqlite  # launches the web editor",
)

Edits made by the user are attributed to them with their ORCiD in the record's `col__modified_by` field.
The ORCID iD is supplied by the `HIVE_ORCID` environment variable, the `--orcid` option, or the config file.
The config file can be managed with:

#raw(
  block: true,
  lang: "sh",
  "hive config set orcid 0000-0002-1825-0097   # sets the ORCID iD
hive config get orcid                        # get the ORCID iD
hive config path                             # show where the config file is",
)

==== Data validation

`hive` uses `gsvalidator` to flag data issues defined in the validation rulesets.
It can be run in the TUI, WUI, or by using the commandline:

#raw(
  block: true,
  lang: "sh",
  "hive validate dataset.sqlite   # run the validation engine on an SFGA archive",
)

Data validations are also run when a record is saved to provide immediate feedback on data issues.
When an SFGA archive is opened for editing by `hive`, it adds a `__gsvalidator_results` table to store the validation results.
The `__` prefix indicates that it is a supplemental table added to the SFGA schema.
The `v0.0.1` release includes the clb_sfga and hive_sfga rulesets.
Full rulesets can be disabled, individual rules can be muted, and the severity of rules can be changed:

#raw(
  block: true,
  lang: "sh",
  "hive ruleset disable dataset.sqlite clb                  # disable a ruleset
hive ruleset enable dataset.sqlite clb                   # turn it back on
hive rule mute dataset.sqlite clb_doi_invalid            # turn off one rule
hive rule severity dataset.sqlite clb_doi_invalid error  # change rule severity
hive rule reset dataset.sqlite clb_doi_invalid           # restore rule defaults",
)

In future releases we plan on providing more rules and rulesets for BDQ, ChecklistBank, Hive, and TaxonWorks.
We plan on also adding a rules editor to `hive` so that users will have the ability to define their own data validation rules and rulesets specific to their research needs.

==== User interface

Presently, the `hive` TUI and WUI provide 4 main screens: metadata, taxa, references and issues.
Metadata for the database including people and organizations can be viewed or edited in the metadata screen and saves into the SFGA metadata table.
The taxa screen provides a browseable tree of the taxonomic classification in which taxa can be viewed or edited.
The tree also enables easily adding new children or sister taxa.
From a taxon page, name relations and synonyms can be added, moved, or removed.
`hive` provides a simple interface for entering scientific names, which are parsed by GNparser @gnparser into atomized fields.
References can be cited by searching the SFGA reference table.
If the reference is not already in the database, then references can be quickly added by using BHLnames @Mozzherin_Ower_2020 @Ower_Mozzherin_2021 to find the page of the original description in Biodiversity Heritage Library @gwinn2009biodiversity, by DOI lookup from OpenAlex @priem2022openalex, or by pasting in BibTeX @patashnik1988bibtexing which is parsed locally into the proper reference fields.
The issues screen shows output from `gsvalidator` with the ability to filter by table, severity, or issue type.
Links are provided to records with issues to easily navigate to them to fix the issue.
Typing `r` in the TUI or clicking the recompute button in the WUI re-runs `gsvalidator` on the full database.


=== gndb

GNverifier @mozzherin2024gnverifier is a high-throughput name-verification service that resolves scientific names using hundreds of authoritative biodiversity data sources.
GNverifier can also be run locally, offering the advantage of using a custom set of datasets for verification.
Running an instance requires loading those sources into a PostgreSQL database; `gndb` automates that loading step, taking SFGA archives as its sole input.

#figure(
  placement: none, caption: [Data-flow overview of `gndb populate`.
  Multiple SFGA archives are loaded into the `gnames` PostgreSQL database; GNverifier queries that database directly (dashed arrow).], gndb-figure,
) <gndb-figure>

==== Database lifecycle

`gndb` manages the full lifecycle of the GNverifier PostgreSQL database through four subcommands:

#raw(
  block: true,
  lang: "sh",
  "gndb create    # create the database schema
gndb migrate   # apply schema migrations
gndb populate  # load SFGA sources into the database
gndb optimize  # build indexes for fast verification",
)

==== Populating from SFGA sources

Sources are declared in `~/.config/gndb/sources.yaml`.
Each entry specifies a numeric ID, a parent directory or URL where the SFGA file lives, and optional metadata overrides.
Source IDs below 1000 are reserved for official GN data sources; IDs 1000 and above are for custom local sources.
`gndb populate` reads the YAML, downloads or opens each SFGA file, and imports data in five ordered phases: dataset metadata, name strings and canonical forms, vernacular names, taxonomic hierarchy, and finally name-string indices.
All five phases use batched inserts for performance (@gndb-figure).

#raw(
  block: true,
  lang: "sh",
  "gndb populate                    # load all sources in sources.yaml
gndb populate --source-ids 1,11  # load specific sources only",
)

==== Fit within the broader pipeline

`gndb` sits at the downstream end of the SFBorg pipeline: `sf` or `harvester` produce SFGA archives from external data, and `gndb` loads those archives into the GNverifier database.
Once `gndb optimize` has built the indexes, the database is ready to serve verification requests.
The separation means that the same SFGA file produced by `sf` can be examined interactively via SQL, archived to Zenodo, and loaded into GNverifier — all without reprocessing the original source data.

==== Performance

Importing SFGA archive of Catalogue of Life XR edition with 8.5 million names and 5.2 million taxa to GNverifier PostgreSQL database takes 24 minutes on a computer with Intel i9-12900KF 24-core processor and 64 GB of memory.


== Conclusions

SFBorg forms a coherent system unified by a single design decision: SFGA, a SQLite database, serves simultaneously as the exchange unit, the live queryable dataset, and the stable contract between tools.

*Schema evolution and backward compatibility.*
The most significant trade-off of the SQLite approach compared with text-based formats is schema compatibility.
A new Darwin Core term or ColDP field is invisible to existing consumers — they simply encounter an extra column they do not recognize and continue working.
A new column in the SFGA schema, by contrast, is a structural change: SQL queries that reference specific columns or rely on schema introspection may fail against a newer file.

We solve this problem by introducing a transparent for the user automatic schema migration on SFGA import event.
This functionality is part of the Fetch() function of SFLIB library.
This migration mechanism is introduced in SFGA v 0.5.1; it supports all subsequent versions.

Before v1.0.0 this tension is managed by semantic versioning with explicit breaking-change declarations; every SFGA file carries a `version` table that records the schema version it was produced with, and `sf update` migrates any older file to the current schema automatically.
After v1.0.0 the schema commits to additive-only evolution: new columns and tables may be added, but nothing will be renamed or removed.
Under that regime `sf update` provides the same automated forward migration, giving users long-term backward compatibility through a single command.
Notably, neither DwCA nor ColDP provide any equivalent migration mechanism; consumers of those formats are expected to handle schema drift silently or fail.

Taken together, the SFBorg ecosystem demonstrates that representing a biodiversity exchange standard as a SQLite schema is not merely theoretically attractive but practically viable.
The same file serves as an archive, a live database, a diff target, and a direct backend for production applications — roles that conventional text-bundle formats require separate tooling to fulfill.

*SFGA as a platform.*
`hive` and `gndb` represent a qualitative step beyond the other tools in the ecosystem: where `sf` and `harvester` treat SFGA as an exchange format to produce or consume, `hive` and `gndb` use it as the stable contract on which a production application is built.
They do not parse SFGA and discard it; they read SFGA directly into a live service, with the schema defining the interface between data producers and data consumers.
This is only the beginning of what that role makes possible.
Any team that needs a queryable, citable, diff-aware biodiversity checklist can adopt SFGA as their database backend without building format parsers or import pipelines.
A universal taxonomic editor like `hive` could open any SFGA file the way a word processor opens a document.
A web-based viewer could make a taxonomist's life work publicly accessible the moment the data are converted.
Diff-based peer review could let reviewers annotate semantic changes between two SFGA versions as naturally as tracked changes work in a manuscript.
Offline field tools could carry a working checklist on a tablet and synchronize edits back through the existing diff mechanism.
The SQL interface also makes SFGA-backed checklists immediately accessible to ColDP-assisted workflows without custom integration.
Each of these directions is a straightforward extension of what the current ecosystem already does.
The SFGA schema, once stable, is not merely an exchange format but a foundation — and the tools described in this paper are the first layer built on it.

= Additional Information

== Dependencies

All tools are written in Go and manage dependencies via Go modules (`go.mod`).
Key dependencies across the ecosystem:

- *sflib* — internal shared library (all tools)
- *gsvalidator* — data validation library presently used only by `hive`
- List other major external Go packages used (e.g. for SQLite driver, name parsing,
  CLI framework), with links and brief roles

Tool-specific dependencies (e.g. gndb → PostgreSQL driver) should be noted per tool.
It is worth noting that all described above applications are standalone binaries compiled for CPUs and Operating Systems that cover vast majority of users.
These files do not require any additional libraries to run.

== Availability and Maintenance

State the current development status of each component (stable / beta / active development).
Describe the maintenance commitment and how the community can contribute
(pull requests, issue tracker, contribution guidelines).


= Acknowledgements

Acknowledge funding sources (grant numbers), the Species File Group, any data providers whose datasets were used for testing, and contributors who do not qualify as authors.


= Author Contributions

List each author's CRediT roles:

- *Author One:* Conceptualization, Software (sflib, SF, gndb), Writing – original draft
- *Author Two:* Methodology, Validation, Writing – review & editing

_(CRediT taxonomy: Conceptualization, Data curation, Formal analysis, Funding acquisition, Investigation, Methodology, Project administration, Resources, Software, Supervision, Validation, Visualization, Writing – original draft, Writing – review & editing)_

#bibliography("./sfborg.bib", style: "ieee.csl")

