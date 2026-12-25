//
//  ViewController.swift
//  LinkSDKExample
//
//  Created by Mesh Connect, Inc
//

import UIKit
import LinkSDK
import SwiftUI

class ViewController: UIViewController, UITextFieldDelegate {
    @IBOutlet var linkTokenTextField: UITextField!
    @IBOutlet var connectAccountButton: UIButton!
    @IBOutlet var statusLabel: UILabel!

    var linkToken: String?
    /// The handler of the Link session on screen, if any.
    private var activeLinkHandler: LinkHandler?
    
    override func viewDidLoad() {
        linkTokenTextField.delegate = self
        connectAccountButton.layer.borderColor = UIColor.black.cgColor
        connectAccountButton.layer.borderWidth = 1
        connectAccountButton.layer.cornerRadius = connectAccountButton.bounds.size.height * 0.5
        
        if let linkToken = UIPasteboard.general.string,
           let linkTokenData = Data(base64Encoded: linkToken),
           let catalogLink = String(data: linkTokenData, encoding: .utf8),
           let _ = URL(string: catalogLink) {
            linkTokenTextField.text = linkToken
            validateLinkToken(linkToken)
        }
    }
    
    @discardableResult func validateLinkToken(_ linkToken: String) -> Bool {
        let configuration = LinkConfiguration(linkToken: linkToken)
        guard configuration.isLinkTokenValid else {
            connectAccountButton.isEnabled = false
            return false
        }
        self.linkToken = linkToken
        connectAccountButton.isEnabled = true
        return true
    }
    
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        guard validateLinkToken(linkTokenTextField.text ?? "") else { return false }
        linkTokenTextField.resignFirstResponder()
        return true
    }
    
    @IBAction func editingChanged(_ sender: Any){
        linkToken = linkTokenTextField.text
        let configuration = LinkConfiguration(linkToken: linkToken ?? "")
        if !configuration.isLinkTokenValid {
            connectAccountButton.isEnabled = false
            return
        }
        connectAccountButton.isEnabled = true
        
    }
    
    /// Opens Link with a link token from a `mesh-ios://link?token=…` test link,
    /// closing a Link session already on screen first.
    func open(linkToken: String) {
        loadViewIfNeeded()
        guard validateLinkToken(linkToken) else {
            statusLabel.text = "The deep link's token is not a valid link token"
            return
        }
        guard presentedViewController != nil else {
            connectAccountTapped(self)
            return
        }
        activeLinkHandler?.closeLink()
        presentWhenDismissed()
    }

    /// Opens Link once the closed session has finished dismissing: UIKit drops a
    /// presentation made mid-transition. Gives up after about two seconds.
    private func presentWhenDismissed(attempts: Int = 20) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            if self.presentedViewController == nil {
                self.connectAccountTapped(self)
            } else if attempts > 0 {
                self.presentWhenDismissed(attempts: attempts - 1)
            }
        }
    }

    @IBAction func connectAccountTapped(_ sender: Any) {
        guard let linkToken else {
            print("linkToken is not assigned")
            return
        }
        
        let settings = LinkSettings(language: "system",         // optional, locale identifier or "system" for the device language
                                    displayFiatCurrency: "USD", // optional, preferred display fiat currency
                                    theme: .system)             // optional, preferred Link theme [light|dark|system]
        
        let onIntegrationConnected: (LinkPayload)->() = { linkPayload in
            var message: String
            switch linkPayload {
            case .accessToken(let accessTokenPayload):
                let accounts = accessTokenPayload.accountTokens.map() { $0.account.accountName }.joined(separator: "\n")
                let brokerName = accessTokenPayload.brokerName
                message = "Successfully connected \(brokerName) account(s):\n\(accounts)"
                print(accessTokenPayload)
            case .delayedAuth(let delayedAuthPayload):
                let brokerName = delayedAuthPayload.brokerName
                message = "Delayed authentication \(brokerName)"
                print(delayedAuthPayload)
            @unknown default:
                message = "unknown LinkPayload value"
            }
            self.statusLabel.text = message
        }
        var linkHandler: LinkHandler?
        let onTransferFinished: (TransferFinishedPayload)->() = { transferFinishedPayload in
            var message: String
            switch transferFinishedPayload {
            case .success(let successPayload):
                let amount = successPayload.amount
                let symbol = successPayload.symbol
                message = "Transfered \(amount) \(symbol)"
                let fromAddr = successPayload.fromAddress ?? ""
                if fromAddr.count != 0 {
                    message += " from \(fromAddr)"
                }
                let toAddr = successPayload.toAddress ?? ""
                if toAddr.count != 0 {
                    message += " to \(toAddr)"
                }
                let txId = successPayload.txId ?? ""
                if txId.count != 0 {
                    message += " txId \(txId)"
                }
            case .error(let errorPayload):
                message = errorPayload.errorMessage
            @unknown default:
                message = "unknown TransferFinishedPayload value"
            }
            self.statusLabel.text = message
            print(message)
        }
        let onEvent: ([String: Any]?)->() = { payload in
            print("Event: \(payload ?? [:])")
        }
        let onExit: (Bool?)->() = { showAlert in
            // showAlert is true when 'x' button is tapped
            // showAlert is false when 'Done' button is tapped on a Transfer Success screen
            if showAlert ?? false {
                // in case a custom alert is implemented, linkHandler?.closeLink() must be called to close Link
                linkHandler?.showExitAlert() // default Exit alert
            } else {
                linkHandler?.closeLink()
            }
        }
        
        let configuration = LinkConfiguration(
            linkToken: linkToken,
            settings: settings,
            disableDomainWhiteList: false,
            onIntegrationConnected: onIntegrationConnected,
            onTransferFinished: onTransferFinished,
            onEvent: onEvent,
            // onExit is optional, a default alert is shown in case onExit is omitted
            onExit: onExit)
        let result = configuration.createHandler()
        switch result {
        case .failure(let error):
            self.statusLabel.text = error
        case .success(let handler):
            linkHandler = handler
            activeLinkHandler = handler
            handler.present(in: self)
        @unknown default:
            print("unknown LinkResult value")
        }
        linkTokenTextField.text = nil
        connectAccountButton.isEnabled = false
        linkTokenTextField.resignFirstResponder()
    }

}
