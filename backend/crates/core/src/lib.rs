pub mod models;
pub mod sync;

/// Versão atual do schema de operações do protocolo de sincronização suportada pelo servidor.
/// O endpoint `/api/v1/app/releases/latest` nunca anuncia apps com `op_schema_version` maior que este valor.
/// Compatível com clientes v1 (upcast sem perda para v2).
pub const SERVER_OP_SCHEMA_VERSION: i32 = 2;
