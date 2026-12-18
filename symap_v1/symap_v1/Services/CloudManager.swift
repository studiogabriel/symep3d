import Foundation
import FirebaseFirestore
import FirebaseAuth
import SceneKit

struct CloudGlassModel {
    let id: String
    let name: String
    let fileUrl: String
    let scale: Float
    let position: SCNVector3
    let rotation: SCNVector3
}

class CloudManager {
    static let shared = CloudManager()
    private let db = Firestore.firestore()
    var availableModels: [CloudGlassModel] = []
    
    func fetchMyModels(completion: @escaping (Bool) -> Void) {
        guard let user = Auth.auth().currentUser else { completion(false); return }
        
        // Catálogo compartilhado: app de uso interno, todas as contas veem os mesmos modelos.
        // Antes filtrava por ownerId == uid, e contas novas ficavam com o menu de óculos vazio.
        db.collection("models").getDocuments { (snap, err) in
            guard let docs = snap?.documents, err == nil else {
                print("⚠️ Catálogo de modelos não carregou: \(err?.localizedDescription ?? "sem documentos")")
                completion(false)
                return
            }

            // Se o mesmo modelo estiver cadastrado por mais de uma conta, mostra uma vez só
            // (prioriza o documento da própria conta logada).
            var seenNames = Set<String>()
            let uniqueDocs = docs
                .sorted { a, b in
                    let aMine = (a.data()["ownerId"] as? String) == user.uid
                    let bMine = (b.data()["ownerId"] as? String) == user.uid
                    return aMine && !bMine
                }
                .filter { doc in
                    let key = (doc.data()["name"] as? String ?? doc.documentID).lowercased()
                    return seenNames.insert(key).inserted
                }

            self.availableModels = uniqueDocs.map { doc in
                let d = doc.data()
                return CloudGlassModel(
                    id: doc.documentID,
                    name: d["name"] as? String ?? "Sem Nome",
                    fileUrl: d["fileUrl"] as? String ?? "",
                    scale: (d["scale"] as? NSNumber)?.floatValue ?? 0.001,
                    position: SCNVector3(
                        (d["posX"] as? NSNumber)?.floatValue ?? 0,
                        (d["posY"] as? NSNumber)?.floatValue ?? 0.02,
                        (d["posZ"] as? NSNumber)?.floatValue ?? 0.06
                    ),
                    rotation: SCNVector3(
                        (d["rotX"] as? NSNumber)?.floatValue ?? 0,
                        (d["rotY"] as? NSNumber)?.floatValue ?? 0,
                        (d["rotZ"] as? NSNumber)?.floatValue ?? 0
                    )
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            print("🟢 Catálogo carregado: \(self.availableModels.count) modelos")
            completion(true)
        }
    }
    
    func downloadModelFile(url: String, completion: @escaping (URL?) -> Void) {
        guard let u = URL(string: url) else { completion(nil); return }
        let safeName = u.lastPathComponent.replacingOccurrences(of: "/", with: "_")
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)
        
        if FileManager.default.fileExists(atPath: dest.path) {
            completion(dest)
            return
        }
        
        URLSession.shared.downloadTask(with: u) { loc, _, _ in
            guard let loc = loc else { completion(nil); return }
            try? FileManager.default.moveItem(at: loc, to: dest)
            completion(dest)
        }.resume()
    }
}

