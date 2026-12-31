//! Núcleo do app: único dono do disco e da rede.

pub mod api;
pub mod aparelhos;
pub mod atualizacoes;
pub mod banco;
pub mod cache;
pub mod cliente;
pub mod cofre;
pub mod documentos;
pub mod erro;
pub mod fila;
mod frb_generated;
pub mod lixeira;
pub mod local;
pub mod miniaturas;
pub mod nomes;
pub mod nos;
pub mod nucleo;
pub mod sincronia;
pub mod traducao;
pub mod transferencias;

pub use erro::Res;
pub use nucleo::Nucleo;
