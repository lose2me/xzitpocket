use p256::ecdsa::{signature::Signer, Signature, SigningKey};
use p256::pkcs8::EncodePublicKey;
use rand_core::OsRng;
use rand_core::RngCore;
use sha2::{Digest, Sha256};

#[no_mangle]
pub unsafe extern "C" fn nexio_control_random(out: *mut u8, len: u32) -> bool {
    if out.is_null() || len == 0 || len > 64 {
        return false;
    }
    OsRng.try_fill_bytes(std::slice::from_raw_parts_mut(out, len as usize)).is_ok()
}

#[no_mangle]
pub unsafe extern "C" fn nexio_control_public_key(
    key: *const u8,
    out: *mut u8,
    capacity: u32,
) -> u32 {
    if key.is_null() {
        return 0;
    }
    SigningKey::from_slice(std::slice::from_raw_parts(key, 32))
        .ok()
        .and_then(|key| key.verifying_key().to_public_key_der().ok())
        .map_or(0, |der| write_output(der.as_bytes(), out, capacity))
}

#[no_mangle]
pub unsafe extern "C" fn nexio_control_sign(
    key: *const u8,
    message: *const u8,
    len: u32,
    out: *mut u8,
    capacity: u32,
) -> u32 {
    if key.is_null() || message.is_null() || len > 16_384 {
        return 0;
    }
    let Ok(key) = SigningKey::from_slice(std::slice::from_raw_parts(key, 32)) else {
        return 0;
    };
    let data = std::slice::from_raw_parts(message, len as usize);
    let signature: Signature = key.sign(data);
    write_output(signature.to_der().as_bytes(), out, capacity)
}

#[no_mangle]
pub unsafe extern "C" fn nexio_control_sha256(
    message: *const u8,
    len: u32,
    out: *mut u8,
) -> bool {
    if message.is_null() || len > 16_384 {
        return false;
    }
    let hash = Sha256::digest(std::slice::from_raw_parts(message, len as usize));
    write_output(&hash, out, 32) == 32
}

unsafe fn write_output(data: &[u8], out: *mut u8, capacity: u32) -> u32 {
    if out.is_null() || data.len() > capacity as usize {
        return 0;
    }
    std::ptr::copy_nonoverlapping(data.as_ptr(), out, data.len());
    data.len() as u32
}

#[cfg(test)]
mod tests {
    use super::*;
    use p256::ecdsa::{signature::Verifier, VerifyingKey};
    use p256::pkcs8::DecodePublicKey;

    #[test]
    fn signs_control_payload_as_der() {
        let message = b"xzitpocket-control-device\nfixture";
        let key = [1u8; 32];
        let mut public = [0u8; 128];
        let mut signature = [0u8; 80];
        let public_len = unsafe { nexio_control_public_key(key.as_ptr(), public.as_mut_ptr(), 128) };
        let signature_len = unsafe {
            nexio_control_sign(key.as_ptr(), message.as_ptr(), message.len() as u32, signature.as_mut_ptr(), 80)
        };
        let public = VerifyingKey::from_public_key_der(&public[..public_len as usize]).unwrap();
        let signature = Signature::from_der(&signature[..signature_len as usize]).unwrap();
        public.verify(message, &signature).unwrap();
    }
}
