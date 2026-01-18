//
//  AppDelegate.swift
//  MetaGrabGO
//
//  Created by David Zeng on 2020-05-20.
//  Copyright © 2020 David Zeng. All rights reserved.
//

import UIKit
import CoreData

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Override point for customization after application launch.
        
        // Global UITableView appearance settings
        UITableView.appearance().backgroundColor = .clear
        UITableViewCell.appearance().backgroundColor = .clear
        UITableView.appearance().tableFooterView = UIView() // To remove only extra separators below the list
        UITableView.appearance().separatorStyle = .none     // To remove all separators including the actual ones
        
        // Global UINavigationBar appearance settings (moved from ForumView and other potential places)
        UINavigationBar.appearance().titleTextAttributes = [NSAttributedString.Key.foregroundColor: UIColor.white]
        // For navigation bar background color - Ensure appWideAssets is available or use direct color
        // If appWideAssets.uiColors["darkButNotBlack"] is needed, its definition must be accessible here,
        // or the color must be defined directly. For now, using a placeholder or direct hex.
        // UINavigationBar.appearance().barTintColor = appWideAssets.uiColors["darkButNotBlack"]
        UINavigationBar.appearance().barTintColor = hexStringToUIColor(hex: "#2C2F33") // Example direct color
        UINavigationBar.appearance().tintColor = .white
        
        return true
    }

    // MARK: UISceneSession Lifecycle

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Called when a new scene session is being created.
        // Use this method to select a configuration to create the new scene with.
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        // Called when the user discards a scene session.
        // If any sessions were discarded while the application was not running, this will be called shortly after application:didFinishLaunchingWithOptions.
        // Use this method to release any resources that were specific to the discarded scenes, as they will not return.
    }

    // MARK: - Core Data stack

    lazy var persistentContainer: NSPersistentContainer = {
        let container = NSPersistentContainer(name: "MetaGrabGO")
        container.loadPersistentStores(completionHandler: { (storeDescription, error) in
            if let error = error as NSError? {
                // Log the error for debugging. In production, you may want to handle this
                // more gracefully (e.g., show an alert to the user, attempt recovery).
                #if DEBUG
                print("CoreData persistent store load error: \(error), \(error.userInfo)")
                assertionFailure("Failed to load CoreData persistent stores")
                #else
                // In production, log to your analytics/crash reporting service
                print("CoreData persistent store load error: \(error.localizedDescription)")
                #endif
            }
        })
        return container
    }()

    // MARK: - Core Data Saving support

    func saveContext () {
        let context = persistentContainer.viewContext
        if context.hasChanges {
            do {
                try context.save()
            } catch {
                let nserror = error as NSError
                #if DEBUG
                print("CoreData save error: \(nserror), \(nserror.userInfo)")
                assertionFailure("Failed to save CoreData context")
                #else
                print("CoreData save error: \(nserror.localizedDescription)")
                #endif
            }
        }
    }
}

// hexStringToUIColor function might be needed here if appWideAssets is not directly accessible
// For simplicity, assuming it's globally available or defined elsewhere if needed by AppDelegate.
// If not, it should be moved here or to a shared utility file.
// func hexStringToUIColor (hex:String) -> UIColor { ... } // Definition from AppWideAssets.swift
