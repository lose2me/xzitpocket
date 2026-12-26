import { asset } from '@kit.AssetStoreKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { MethodCall } from '@ohos/flutter_ohos';

function query(name: string): asset.AssetMap {
  const attributes: asset.AssetMap = new Map();
  attributes.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto('secret.' + name));
  return attributes;
}

export async function readSecret(name: string): Promise<string|null> {
  const attributes = query(name);
  attributes.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
  try {
    const items = await asset.query(attributes);
    if (!items.length) return null;
    const data = items[0].get(asset.Tag.SECRET) as Uint8Array;
    return util.TextDecoder.create('utf-8', {fatal: true}).decodeToString(data);
  } catch (err) {
    if ((err as BusinessError).code === asset.ErrorCode.NOT_FOUND) return null;
    throw err as Error;
  }
}

export async function writeSecret(name: string, value: string|null): Promise<void> {
  const attributes = query(name);
  if (value === null || value === undefined) {
    try {
      await asset.remove(attributes);
    } catch (err) {
      if ((err as BusinessError).code !== asset.ErrorCode.NOT_FOUND) throw err as Error;
    }
    return;
  }
  attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED);
  attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
  attributes.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(value));
  await asset.add(attributes);
}

export async function aiEnvelope(call: MethodCall): Promise<Uint8Array|Uint8Array[]> {
  const key = call.argument('key') as Uint8Array;
  const iv = call.argument('iv') as Uint8Array;
  const data = call.argument('data') as Uint8Array;
  const seal = call.method === 'sealAi';
  const aesKey = await cryptoFramework.createSymKeyGenerator('AES256').convertKey({data: key});
  const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
  const params: cryptoFramework.GcmParamsSpec = {
    algName: 'GcmParamsSpec',
    iv: {data: iv},
    aad: {data: new Uint8Array()},
    authTag: {data: seal ? new Uint8Array(16) : data.slice(-16)}
  };
  const mode = seal ? cryptoFramework.CryptoMode.ENCRYPT_MODE : cryptoFramework.CryptoMode.DECRYPT_MODE;
  await cipher.init(mode, aesKey, params);
  const result = await cipher.doFinal({data: seal ? data : data.slice(0, -16)});
  if (!seal) return result.data;

  const publicKey = call.argument('publicKey') as Uint8Array;
  const pair = await cryptoFramework.createAsyKeyGenerator('RSA2048').convertKey({data: publicKey}, null);
  const rsa = cryptoFramework.createCipher('RSA2048|PKCS1_OAEP|SHA256|MGF1_SHA256');
  await rsa.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, pair.pubKey, null);
  const wrapped = await rsa.doFinal({data: key});
  return [wrapped.data, result.data];
}
