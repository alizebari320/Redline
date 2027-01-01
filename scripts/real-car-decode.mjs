// Use Node 20+ and npm install @gltf-transform/core @gltf-transform/extensions
// @gltf-transform/functions meshoptimizer; run from their parent directory or
// copy this script there. Decodes an existing model; never generates geometry.
import {NodeIO} from '@gltf-transform/core';
import {ALL_EXTENSIONS} from '@gltf-transform/extensions';
import {dequantize} from '@gltf-transform/functions';
import {MeshoptDecoder} from 'meshoptimizer';
await MeshoptDecoder.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({'meshopt.decoder': MeshoptDecoder});
const [, , source, target] = process.argv;
const doc = await io.read(source);
for (const extension of doc.getRoot().listExtensionsUsed())
    if (extension.extensionName === 'EXT_meshopt_compression') extension.dispose();
await doc.transform(dequantize());
await io.write(target, doc);
